import 'dart:html' as html;

class PaymentNavigationReservation {
  PaymentNavigationReservation(this._window);

  final html.WindowBase? _window;

  bool open(String link) {
    final uri = Uri.tryParse(link);
    if (uri == null || (uri.scheme != 'https' && uri.scheme != 'http')) {
      return false;
    }

    final pendingWindow = _window;
    if (pendingWindow != null && pendingWindow.closed != true) {
      pendingWindow.location.href = uri.toString();
    } else {
      html.window.location.href = uri.toString();
    }
    return true;
  }

  void close() {
    final pendingWindow = _window;
    if (pendingWindow != null && pendingWindow.closed != true) {
      pendingWindow.close();
    }
  }
}

PaymentNavigationReservation reservePaymentNavigation() =>
    PaymentNavigationReservation(html.window.open('about:blank', '_blank'));
