import 'dart:js_interop';

import 'package:web/web.dart' as web;

bool Function()? _wouldLose;
JSFunction? _listener;

/// While [wouldLose] says so, closing or reloading the tab makes the browser
/// ask first. Null stops asking.
void guardPageUnload(bool Function()? wouldLose) {
  _wouldLose = wouldLose;
  if (wouldLose == null || _listener != null) return;
  _listener = ((web.Event event) {
    if (_wouldLose?.call() ?? false) {
      event.preventDefault();
      // Older browsers ask only when this is set.
      (event as web.BeforeUnloadEvent).returnValue = '';
    }
  }).toJS;
  web.window.addEventListener('beforeunload', _listener);
}
