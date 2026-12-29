import 'package:dominio/dominio.dart';
import 'package:scapematch/features/account/domain/current_user.dart';

/// Sessão local. O Supabase Auth entra no lugar desta interface.
abstract class AuthRepository {
  CurrentUser? get signedInUser;

  /// Mensagem de erro, ou nulo quando entrou.
  Future<String?> signIn({required String email, required String password});

  /// Cria a conta. Nulo quando a sessão já existe.
  /// `signupAwaitingEmailConfirmation` quando o e-mail ainda precisa
  /// ser aberto. Qualquer outra string é erro.
  ///
  /// [cityId] vai no perfil via metadado do gatilho `handle_new_user`.
  Future<String?> signUp({
    required String name,
    required String email,
    required String password,
    required DateTime birthDate,
    required DateTime now,
    required bool acceptedTerms,
    String? cityId,
    String? referralCode,
    String? phone,
    String? guardianName,
    String? guardianContact,
    bool guardianConfirmed = false,
  });

  /// Reenvia o e-mail de confirmação do cadastro. Nulo quando saiu.
  Future<String?> resendSignupEmail({required String email});

  /// Manda o e-mail para quem ainda não tem conta criar o código.
  /// Nulo quando o pedido saiu.
  Future<String?> requestHouseReferralCode({
    required String name,
    required String email,
  });

  /// Pede o e-mail de nova senha. Nulo quando o pedido foi aceito.
  Future<String?> requestPasswordReset({required String email});

  /// Troca a senha de quem está na sessão. Nulo quando a senha nova valeu.
  Future<String?> changePassword({required String password});

  /// Abre o Google. Nulo quando o navegador foi aberto ou a sessão nasceu.
  /// A frase é erro, cancelamento, popup bloqueado ou provedor desligado.
  Future<String?> signInWithGoogle();

  /// Completa o cadastro de quem entrou só com o Google: nome, idade mínima,
  /// aceite e, se vier, cidade, telefone e indicação. Nulo quando gravou.
  Future<String?> completeGoogleProfile({
    required String name,
    required DateTime birthDate,
    required DateTime now,
    required bool acceptedTerms,
    String? cityId,
    String? referralCode,
    String? phone,
    String? guardianName,
    String? guardianContact,
    bool guardianConfirmed = false,
  });

  /// Nome sugerido pelo Google, antes de a pessoa confirmar.
  String get suggestedName;

  /// E-mail da sessão, quando o provedor informou um.
  String? get sessionEmail;

  /// Relê o perfil depois do login. A implementação em memória não faz nada.
  Future<void> refresh() async {}

  /// Verdadeiro quando o servidor já disse se há foto e usuário.
  /// A memória de exemplo já nasce confirmada.
  bool get profileConfirmed => true;

  /// Lê o cache local da foto antes do primeiro quadro, quando houver.
  Future<void> prepare() async {}

  /// Grava a data de nascimento quando o perfil ainda não tem uma.
  /// Respeita `profiles_birth_once`. Nulo quando gravou.
  Future<String?> saveBirthDate({
    required DateTime birthDate,
    required DateTime now,
    String? guardianName,
    String? guardianContact,
    bool guardianConfirmed = false,
  });

  /// Grava ou apaga a foto do perfil. Nulo quando a linha foi atualizada.
  Future<String?> saveAvatarUrl(String? url);

  Future<void> signOut();

  /// Aceites desta sessão de exemplo. A conta real grava pela função accept_terms.
  List<LegalAcceptance> get acceptances;
}
