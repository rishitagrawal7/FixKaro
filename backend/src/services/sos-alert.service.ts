export interface ISosAlertProvider {
  sendSms(to: string, message: string): Promise<boolean>;
  sendWhatsApp(to: string, message: string): Promise<boolean>;
}

export interface SosDispatchResult {
  channel: 'SMS' | 'WHATSAPP';
  to: string;
  delivered: boolean;
  attempts: number;
  error?: string;
}

class DefaultSosAlertProvider implements ISosAlertProvider {
  async sendSms(to: string, message: string): Promise<boolean> {
    if (!to) return false;
    return true;
  }

  async sendWhatsApp(to: string, message: string): Promise<boolean> {
    if (!to) return false;
    return true;
  }
}

let activeProvider: ISosAlertProvider = new DefaultSosAlertProvider();

export function setSosAlertProvider(provider: ISosAlertProvider | null): void {
  activeProvider = provider ?? new DefaultSosAlertProvider();
}

export function getSosAlertProvider(): ISosAlertProvider {
  return activeProvider;
}

export async function dispatchSosWithRetry(
  to: string,
  message: string,
  channel: 'SMS' | 'WHATSAPP',
  maxAttempts = 3,
): Promise<SosDispatchResult> {
  let attempts = 0;
  let lastError: string | undefined;
  while (attempts < maxAttempts) {
    attempts++;
    try {
      const ok =
        channel === 'WHATSAPP'
          ? await activeProvider.sendWhatsApp(to, message)
          : await activeProvider.sendSms(to, message);
      if (ok) {
        return { channel, to, delivered: true, attempts };
      }
      lastError = 'Provider returned false';
    } catch (err: any) {
      lastError = err?.message || String(err);
    }
  }
  return { channel, to, delivered: false, attempts, error: lastError };
}
