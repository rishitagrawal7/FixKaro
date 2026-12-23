import '../../../core/network/api_client.dart';
import '../../../core/network/api_config.dart';
import '../../../core/network/auth_repository.dart';
import '../../worker/data/worker_repository.dart';
import 'truecaller_login.dart';

/// The customer app's 1-tap login: our server's endpoints, then the same session set-up as the OTP login.
TruecallerLoginFlow customerTruecallerFlow({TruecallerGateway? gateway}) => TruecallerLoginFlow(
      gateway: gateway ?? TcSdkGateway(),
      fetchState: () async {
        final data = await ApiClient().post(ApiConfig.truecallerState, body: <String, dynamic>{}) as Map<String, dynamic>;
        return data['state'] as String;
      },
      verify: ({required authorizationCode, required state, required codeVerifier}) async {
        final data = await ApiClient().post(
          ApiConfig.truecallerVerify,
          body: {'authorizationCode': authorizationCode, 'state': state, 'codeVerifier': codeVerifier},
        ) as Map<String, dynamic>;
        await AuthRepository.instance.signInWithServerSession(data);
      },
    );

/// The worker app's 1-tap login.
TruecallerLoginFlow workerTruecallerFlow({TruecallerGateway? gateway}) => TruecallerLoginFlow(
      gateway: gateway ?? TcSdkGateway(),
      fetchState: () => WorkerRepository.instance.truecallerState(),
      verify: ({required authorizationCode, required state, required codeVerifier}) async {
        final ok = await WorkerRepository.instance.signInWithTruecaller(
          authorizationCode: authorizationCode,
          state: state,
          codeVerifier: codeVerifier,
        );
        if (!ok) {
          // The server's own answer (a 503 with Retry-After is not a refusal), else a plain refusal
          throw WorkerRepository.instance.lastLoginError ??
              ApiException(
                code: WorkerRepository.instance.lastLoginErrorCode ?? 'TRUECALLER_REJECTED',
                message: 'Truecaller sign-in was refused',
                statusCode: 401,
              );
        }
      },
    );
