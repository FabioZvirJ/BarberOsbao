// Botão oficial do Google (Google Identity Services) só existe na web.
// No mobile/desktop o login usa GoogleSignIn.instance.authenticate().
export 'google_web_button_stub.dart'
    if (dart.library.js_interop) 'google_web_button_web.dart';
