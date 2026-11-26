// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'package:blick_desktop/platform/status_item.dart';
import 'package:dbus/dbus.dart';
import 'package:flutter_test/flutter_test.dart';

const _menuInterface = 'com.canonical.dbusmenu';

Future<List<DBusValue>> _call(
  DbusMenu menu,
  String name,
  List<DBusValue> values,
) async {
  final response = await menu.handleMethodCall(
    DBusMethodCall(
      sender: null,
      interface: _menuInterface,
      name: name,
      values: values,
    ),
  );
  return (response as DBusMethodSuccessResponse).returnValues;
}

Future<List<DBusValue>> _getLayout(DbusMenu menu, int depth) => _call(
  menu,
  'GetLayout',
  [DBusInt32(0), DBusInt32(depth), DBusArray.string([])],
);

Future<void> _click(DbusMenu menu, int id, [String event = 'clicked']) => _call(
  menu,
  'Event',
  [DBusInt32(id), DBusString(event), DBusVariant(DBusInt32(0)), DBusUint32(0)],
);

Map<String, DBusValue> _props(DBusValue layout) =>
    layout.asStruct()[1].asStringVariantDict();

List<DBusValue> _children(DBusValue layout) =>
    layout.asStruct()[2].asArray().map((child) => child.asVariant()).toList();

int _id(DBusValue layout) => layout.asStruct()[0].asInt32();

void main() {
  late List<String> taps;
  late DbusMenu menu;

  setUp(() async {
    taps = [];
    menu = DbusMenu();
    await menu.setItems([
      TrayMenuItem(label: 'Open', onTap: () => taps.add('open')),
      const TrayMenuItem.separator(),
      TrayMenuItem(
        label: 'Notifications',
        checked: true,
        onTap: () => taps.add('notifications'),
      ),
      TrayMenuItem(
        label: 'Snooze',
        children: [
          TrayMenuItem(label: '10 minutes', onTap: () => taps.add('10')),
          TrayMenuItem(
            label: 'Disabled',
            enabled: false,
            onTap: () => taps.add('disabled'),
          ),
        ],
      ),
    ]);
  });

  test('the full layout carries ids, types and toggle state', () async {
    final root = (await _getLayout(menu, -1))[1];
    expect(_id(root), 0);
    expect(_props(root)['children-display'], DBusString('submenu'));

    final top = _children(root);
    expect(top.map(_id), [1, 2, 3, 4]);
    expect(_props(top[0])['label'], DBusString('Open'));
    expect(_props(top[0])['enabled'], DBusBoolean(true));
    expect(_props(top[0]).containsKey('toggle-type'), isFalse);
    expect(_props(top[1])['type'], DBusString('separator'));
    expect(_props(top[2])['toggle-type'], DBusString('checkmark'));
    expect(_props(top[2])['toggle-state'], DBusInt32(1));

    expect(_props(top[3])['children-display'], DBusString('submenu'));
    final nested = _children(top[3]);
    expect(nested.map(_id), [5, 6]);
    expect(_props(nested[1])['enabled'], DBusBoolean(false));
  });

  test('depth limits how far the layout descends', () async {
    final root = (await _getLayout(menu, 1))[1];
    expect(_children(_children(root)[3]), isEmpty);
  });

  test('an unchecked item reports toggle state 0', () async {
    await menu.setItems([const TrayMenuItem(label: 'Mute', checked: false)]);
    final root = (await _getLayout(menu, -1))[1];
    expect(_props(_children(root).single)['toggle-state'], DBusInt32(0));
  });

  test('setItems raises the revision that GetLayout returns', () async {
    final before = (await _getLayout(menu, 0)).first.asUint32();
    await menu.setItems([]);
    expect((await _getLayout(menu, 0)).first.asUint32(), before + 1);
  });

  test('a clicked event runs the item onTap', () async {
    await _click(menu, 3);
    await _click(menu, 5);
    expect(taps, ['notifications', '10']);
  });

  test('other events, disabled items and unknown ids do nothing', () async {
    await _click(menu, 1, 'hovered');
    await _click(menu, 6);
    await _click(menu, 99);
    expect(taps, isEmpty);
  });

  test('an event group dispatches each click', () async {
    DBusValue event(int id) => DBusStruct([
      DBusInt32(id),
      DBusString('clicked'),
      DBusVariant(DBusInt32(0)),
      DBusUint32(0),
    ]);
    await _call(menu, 'EventGroup', [
      DBusArray(DBusSignature('(isvu)'), [event(1), event(3)]),
    ]);
    expect(taps, ['open', 'notifications']);
  });

  test('GetGroupProperties answers for known ids only', () async {
    final result = await _call(menu, 'GetGroupProperties', [
      DBusArray.int32([1, 99]),
      DBusArray.string([]),
    ]);
    final entries = result.single.asArray();
    expect(entries, hasLength(1));
    expect(entries.single.asStruct()[0], DBusInt32(1));
  });
}
