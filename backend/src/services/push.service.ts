import { getGoogleAccessToken, getServiceAccount } from './google-auth.service.js';

export interface PushPayload {
  title: string;
  body: string;
  data?: Record<string, string>;
}

/** UNREGISTERED means the device token is dead and should be deleted. */
export type PushResult = 'DELIVERED' | 'FAILED' | 'UNREGISTERED' | 'NOT_CONFIGURED';

export const isPushConfigured = (): boolean => getServiceAccount() !== null;

/** Sends one notification through the FCM HTTP v1 API. Never throws. */
export async function sendPush(
  deviceToken: string,
  payload: PushPayload,
  maxAttempts = 2,
  timeoutMs = 5000
): Promise<PushResult> {
  const account = getServiceAccount();
  if (!account) return 'NOT_CONFIGURED';

  for (let attempt = 1; attempt <= maxAttempts; attempt++) {
    try {
      const accessToken = await getGoogleAccessToken(account, timeoutMs);
      const response = await fetch(`https://fcm.googleapis.com/v1/projects/${account.projectId}/messages:send`, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json', Authorization: `Bearer ${accessToken}` },
        body: JSON.stringify({
          message: {
            token: deviceToken,
            notification: { title: payload.title, body: payload.body },
            data: payload.data ?? {},
            android: { priority: 'high' }
          }
        }),
        signal: AbortSignal.timeout(timeoutMs)
      });
      if (response.ok) return 'DELIVERED';

      const error = (await response.json().catch(() => null)) as any;
      const codes: string[] = (error?.error?.details ?? []).map((d: any) => d?.errorCode);
      if (codes.includes('UNREGISTERED')) return 'UNREGISTERED';
      // Other 4xx will not succeed on retry, except rate limiting
      if (response.status < 500 && response.status !== 429) return 'FAILED';
    } catch {
      // Timeout or network error: try again
    }
  }
  return 'FAILED';
}

/** Looks up a user's device and notifies it, forgetting devices that no longer exist. */
export async function sendPushToUser(prisma: any, userId: string, payload: PushPayload): Promise<boolean> {
  if (!isPushConfigured() || typeof prisma?.deviceFcmToken?.findUnique !== 'function') return false;
  try {
    const device = await prisma.deviceFcmToken.findUnique({ where: { userId } });
    if (!device?.token) return false;
    const result = await sendPush(device.token, payload);
    if (result === 'UNREGISTERED') {
      // Match the token too: the user may have registered a new device meanwhile
      await prisma.deviceFcmToken.deleteMany({ where: { userId, token: device.token } });
    }
    return result === 'DELIVERED';
  } catch {
    return false;
  }
}
