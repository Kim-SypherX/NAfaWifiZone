import 'redirect_stub.dart'
    if (dart.library.html) 'redirect_web.dart'
    if (dart.library.io) 'redirect_io.dart';

void openUrlInBrowser(String url) {
  redirectToUrl(url);
}
