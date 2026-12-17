import 'dart:js_interop';

@JS('tasklyRequest')
external JSPromise<JSBoolean> _request();
@JS('tasklyNotify')
external JSBoolean _notify(JSString title, JSString body, JSString tag);

Future<bool> request() async => (await _request().toDart).toDart;
bool notify(String title, String body, String tag) =>
    _notify(title.toJS, body.toJS, tag.toJS).toDart;
