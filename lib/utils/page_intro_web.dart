import 'dart:js_interop';

// Set by web/index.html.
@JS('showtimeIntro')
external _PageIntro? get _pageIntro;

extension type _PageIntro(JSObject _) implements JSObject {
  external double takeOver();
}

double takeOverPageIntro() => (_pageIntro?.takeOver() ?? 0).clamp(0.0, 1.0);
