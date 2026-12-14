import 'package:flutter/widgets.dart';
import 'package:google_sign_in_web/web_only.dart' as gsi_web;

/// Na web o google_sign_in 7 não suporta authenticate(): o login acontece pelo
/// botão renderizado pelo próprio Google, e o resultado chega em
/// GoogleSignIn.instance.authenticationEvents (tratado na LoginPage).
Widget buildGoogleWebButton() {
  return gsi_web.renderButton(
    configuration: gsi_web.GSIButtonConfiguration(
      type: gsi_web.GSIButtonType.standard,
      theme: gsi_web.GSIButtonTheme.filledBlack,
      size: gsi_web.GSIButtonSize.large,
      text: gsi_web.GSIButtonText.continueWith,
      shape: gsi_web.GSIButtonShape.pill,
      logoAlignment: gsi_web.GSIButtonLogoAlignment.center,
      minimumWidth: 160,
      locale: 'pt-BR',
    ),
  );
}
