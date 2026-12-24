import 'dart:js_interop';

@JS('Notification.requestPermission')
external JSPromise<JSString> _permission();
@JS('Notification')
extension type _Notification._(JSObject _) implements JSObject {
  external _Notification(String title, JSObject options);
}
Future<bool> enable() async => (await _permission().toDart).toDart == 'granted';
void show(String message) {
  try {
    _Notification(
      'Kleintje · Fles verlopen',
      {'body': message}.jsify() as JSObject,
    );
  } catch (_) {}
}
