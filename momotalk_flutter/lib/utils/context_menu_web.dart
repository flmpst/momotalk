import 'dart:html';

void disableBrowserContextMenu() {
  document.onContextMenu.listen((e) => e.preventDefault());
}
