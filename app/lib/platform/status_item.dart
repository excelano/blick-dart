// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:dbus/dbus.dart';

// A tray icon on Linux is a StatusNotifierItem, with its menu served over the
// dbusmenu protocol: the panel reads both from this process over the session
// bus. Only the parts a plain menu of labels needs are implemented.

const _itemInterface = 'org.kde.StatusNotifierItem';
const _menuInterface = 'com.canonical.dbusmenu';
const _watcherName = 'org.kde.StatusNotifierWatcher';
const _pixmapSignature = '(iiay)';

/// One size of an icon: ARGB32 pixels, four bytes each, alpha first.
typedef TrayPixmap = ({int width, int height, Uint8List argb});

class TrayMenuItem {
  final String label;
  final bool enabled;
  final bool? checked;
  final void Function()? onTap;
  final List<TrayMenuItem> children;
  final bool _isSeparator;

  const TrayMenuItem({
    required this.label,
    this.enabled = true,
    this.checked,
    this.onTap,
    this.children = const [],
  }) : _isSeparator = false;

  const TrayMenuItem.separator()
    : label = '',
      enabled = true,
      checked = null,
      onTap = null,
      children = const [],
      _isSeparator = true;
}

class _MenuNode {
  final int id;
  final TrayMenuItem? item;
  final List<_MenuNode> children;

  const _MenuNode(this.id, this.item, this.children);

  Map<String, DBusValue> get properties {
    final item = this.item;
    if (item == null) {
      return {'children-display': DBusString('submenu')};
    }
    if (item._isSeparator) {
      return {'type': DBusString('separator'), 'visible': DBusBoolean(true)};
    }
    final checked = item.checked;
    return {
      'label': DBusString(item.label),
      'enabled': DBusBoolean(item.enabled),
      'visible': DBusBoolean(true),
      if (children.isNotEmpty) 'children-display': DBusString('submenu'),
      if (checked != null) ...{
        'toggle-type': DBusString('checkmark'),
        'toggle-state': DBusInt32(checked ? 1 : 0),
      },
    };
  }

  DBusValue layout(int depth) => DBusStruct([
    DBusInt32(id),
    DBusDict.stringVariant(properties),
    DBusArray(DBusSignature('v'), [
      if (depth != 0)
        ...children.map((child) => DBusVariant(child.layout(depth - 1))),
    ]),
  ]);
}

/// The com.canonical.dbusmenu object at /MenuBar. Ids are assigned depth-first
/// from 1 each time the items are set; id 0 is the root.
class DbusMenu extends DBusObject {
  final _nodes = <int, _MenuNode>{};
  var _revision = 0;

  DbusMenu() : super(DBusObjectPath('/MenuBar')) {
    _build(const []);
  }

  Future<void> setItems(List<TrayMenuItem> items) {
    _build(items);
    _revision++;
    return emitSignal(_menuInterface, 'LayoutUpdated', [
      DBusUint32(_revision),
      DBusInt32(0),
    ]);
  }

  void _build(List<TrayMenuItem> items) {
    _nodes.clear();
    var nextId = 1;
    List<_MenuNode> nodes(List<TrayMenuItem> items) => [
      for (final item in items)
        () {
          final id = nextId++;
          return _nodes[id] = _MenuNode(id, item, nodes(item.children));
        }(),
    ];
    _nodes[0] = _MenuNode(0, null, nodes(items));
  }

  void _click(int id) {
    final item = _nodes[id]?.item;
    if (item != null && item.enabled) item.onTap?.call();
  }

  @override
  List<DBusIntrospectInterface> introspect() => [
    DBusIntrospectInterface(
      _menuInterface,
      methods: [
        _method('GetLayout', [
          ('i', 'parentId', true),
          ('i', 'recursionDepth', true),
          ('as', 'propertyNames', true),
          ('u', 'revision', false),
          ('(ia{sv}av)', 'layout', false),
        ]),
        _method('GetGroupProperties', [
          ('ai', 'ids', true),
          ('as', 'propertyNames', true),
          ('a(ia{sv})', 'properties', false),
        ]),
        _method('GetProperty', [
          ('i', 'id', true),
          ('s', 'name', true),
          ('v', 'value', false),
        ]),
        _method('Event', [
          ('i', 'id', true),
          ('s', 'eventId', true),
          ('v', 'data', true),
          ('u', 'timestamp', true),
        ]),
        _method('EventGroup', [
          ('a(isvu)', 'events', true),
          ('ai', 'idErrors', false),
        ]),
        _method('AboutToShow', [('i', 'id', true), ('b', 'needUpdate', false)]),
        _method('AboutToShowGroup', [
          ('ai', 'ids', true),
          ('ai', 'updatesNeeded', false),
          ('ai', 'idErrors', false),
        ]),
      ],
      signals: [
        DBusIntrospectSignal(
          'LayoutUpdated',
          args: [
            DBusIntrospectArgument(
              DBusSignature('u'),
              DBusArgumentDirection.out,
              name: 'revision',
            ),
            DBusIntrospectArgument(
              DBusSignature('i'),
              DBusArgumentDirection.out,
              name: 'parent',
            ),
          ],
        ),
      ],
      properties: [
        _property('Version', 'u'),
        _property('TextDirection', 's'),
        _property('Status', 's'),
        _property('IconThemePath', 'as'),
      ],
    ),
  ];

  static final _menuProperties = <String, DBusValue>{
    'Version': DBusUint32(3),
    'TextDirection': DBusString('ltr'),
    'Status': DBusString('normal'),
    'IconThemePath': DBusArray.string([]),
  };

  @override
  Future<DBusMethodResponse> getProperty(String interface, String name) async {
    final value = interface == _menuInterface ? _menuProperties[name] : null;
    return value == null
        ? DBusMethodErrorResponse.unknownProperty()
        : DBusGetPropertyResponse(value);
  }

  @override
  Future<DBusMethodResponse> getAllProperties(String interface) async =>
      DBusGetAllPropertiesResponse(
        interface == _menuInterface ? _menuProperties : {},
      );

  @override
  Future<DBusMethodResponse> handleMethodCall(DBusMethodCall methodCall) async {
    if (methodCall.interface != _menuInterface) {
      return DBusMethodErrorResponse.unknownInterface();
    }
    final args = methodCall.values;
    switch (methodCall.name) {
      case 'GetLayout':
        final parent = _nodes[args[0].asInt32()];
        if (parent == null) {
          return DBusMethodErrorResponse.failed('no menu item');
        }
        return DBusMethodSuccessResponse([
          DBusUint32(_revision),
          parent.layout(args[1].asInt32()),
        ]);
      case 'GetGroupProperties':
        return DBusMethodSuccessResponse([
          DBusArray(DBusSignature('(ia{sv})'), [
            for (final id in args[0].asInt32Array())
              if (_nodes[id] case final node?)
                DBusStruct([
                  DBusInt32(id),
                  DBusDict.stringVariant(node.properties),
                ]),
          ]),
        ]);
      case 'GetProperty':
        final value = _nodes[args[0].asInt32()]?.properties[args[1].asString()];
        return value == null
            ? DBusMethodErrorResponse.failed('no such property')
            : DBusMethodSuccessResponse([DBusVariant(value)]);
      case 'Event':
        if (args[1].asString() == 'clicked') _click(args[0].asInt32());
        return DBusMethodSuccessResponse();
      case 'EventGroup':
        for (final event in args[0].asArray().map((e) => e.asStruct())) {
          if (event[1].asString() == 'clicked') _click(event[0].asInt32());
        }
        return DBusMethodSuccessResponse([DBusArray.int32([])]);
      case 'AboutToShow':
        return DBusMethodSuccessResponse([DBusBoolean(false)]);
      case 'AboutToShowGroup':
        return DBusMethodSuccessResponse([
          DBusArray.int32([]),
          DBusArray.int32([]),
        ]);
    }
    return DBusMethodErrorResponse.unknownMethod();
  }
}

/// The org.kde.StatusNotifierItem object at /StatusNotifierItem.
class StatusNotifierItem extends DBusObject {
  final String title;
  final void Function() onActivate;
  TrayPixmap icon;
  var _tooltip = '';

  StatusNotifierItem({
    required this.title,
    required this.icon,
    required this.onActivate,
  }) : super(DBusObjectPath('/StatusNotifierItem'));

  Future<void> setIcon(TrayPixmap newIcon) {
    icon = newIcon;
    return emitSignal(_itemInterface, 'NewIcon');
  }

  Future<void> setTooltip(String text) {
    _tooltip = text;
    return emitSignal(_itemInterface, 'NewToolTip');
  }

  static DBusValue _pixmaps(List<TrayPixmap> pixmaps) =>
      DBusArray(DBusSignature(_pixmapSignature), [
        for (final pixmap in pixmaps)
          DBusStruct([
            DBusInt32(pixmap.width),
            DBusInt32(pixmap.height),
            DBusArray.byte(pixmap.argb),
          ]),
      ]);

  Map<String, DBusValue> get _properties => {
    'Category': DBusString('Communications'),
    'Id': DBusString('blick'),
    'Title': DBusString(title),
    'Status': DBusString('Active'),
    'WindowId': DBusUint32(0),
    'IconName': DBusString(''),
    'IconPixmap': _pixmaps([icon]),
    'IconThemePath': DBusString(''),
    'IconAccessibleDesc': DBusString(title),
    'ToolTip': DBusStruct([
      DBusString(''),
      _pixmaps([]),
      DBusString(_tooltip),
      DBusString(''),
    ]),
    'ItemIsMenu': DBusBoolean(false),
    'Menu': DBusObjectPath('/MenuBar'),
  };

  @override
  List<DBusIntrospectInterface> introspect() => [
    DBusIntrospectInterface(
      _itemInterface,
      methods: [
        _method('Activate', [('i', 'x', true), ('i', 'y', true)]),
        _method('SecondaryActivate', [('i', 'x', true), ('i', 'y', true)]),
        _method('ContextMenu', [('i', 'x', true), ('i', 'y', true)]),
        _method('Scroll', [('i', 'delta', true), ('s', 'orientation', true)]),
      ],
      signals: [
        DBusIntrospectSignal('NewIcon'),
        DBusIntrospectSignal('NewToolTip'),
      ],
      properties: [
        _property('Category', 's'),
        _property('Id', 's'),
        _property('Title', 's'),
        _property('Status', 's'),
        _property('WindowId', 'u'),
        _property('IconName', 's'),
        _property('IconPixmap', 'a$_pixmapSignature'),
        _property('IconThemePath', 's'),
        _property('IconAccessibleDesc', 's'),
        _property(
          'ToolTip',
          '(sa$_pixmapSignature'
              'ss)',
        ),
        _property('ItemIsMenu', 'b'),
        _property('Menu', 'o'),
      ],
    ),
  ];

  @override
  Future<DBusMethodResponse> getProperty(String interface, String name) async {
    final value = interface == _itemInterface ? _properties[name] : null;
    return value == null
        ? DBusMethodErrorResponse.unknownProperty()
        : DBusGetPropertyResponse(value);
  }

  @override
  Future<DBusMethodResponse> getAllProperties(String interface) async =>
      DBusGetAllPropertiesResponse(
        interface == _itemInterface ? _properties : {},
      );

  @override
  Future<DBusMethodResponse> handleMethodCall(DBusMethodCall methodCall) async {
    if (methodCall.interface != _itemInterface) {
      return DBusMethodErrorResponse.unknownInterface();
    }
    switch (methodCall.name) {
      case 'Activate':
        onActivate();
        return DBusMethodSuccessResponse();
      case 'SecondaryActivate' || 'ContextMenu' || 'Scroll':
        return DBusMethodSuccessResponse();
    }
    return DBusMethodErrorResponse.unknownMethod();
  }
}

DBusIntrospectMethod _method(
  String name,
  List<(String type, String name, bool isInput)> args,
) => DBusIntrospectMethod(
  name,
  args: [
    for (final (type, argName, isInput) in args)
      DBusIntrospectArgument(
        DBusSignature(type),
        isInput ? DBusArgumentDirection.in_ : DBusArgumentDirection.out,
        name: argName,
      ),
  ],
);

DBusIntrospectProperty _property(String name, String type) =>
    DBusIntrospectProperty(
      name,
      DBusSignature(type),
      access: DBusPropertyAccess.read,
    );

/// The tray icon and its menu on the session bus.
class StatusItem {
  final DBusClient _client;
  final StatusNotifierItem _item;
  final DbusMenu _menu;
  final StreamSubscription<DBusNameOwnerChangedEvent> _watcherChanges;
  final String _busName;

  StatusItem._(
    this._client,
    this._item,
    this._menu,
    this._watcherChanges,
    this._busName,
  );

  /// Exports the item and its menu, then registers with the panel's watcher,
  /// and again whenever the watcher restarts. Returns null when there is no
  /// session bus or no watcher. The menu is set before registering because the
  /// GNOME AppIndicator extension reads it once at registration and never
  /// opens a menu it first read empty.
  static Future<StatusItem?> start({
    required String title,
    required TrayPixmap icon,
    required void Function() onActivate,
    List<TrayMenuItem> menuItems = const [],
  }) async {
    final client = DBusClient.session();
    try {
      if (!await client.nameHasOwner(_watcherName)) {
        await client.close();
        return null;
      }
      final item = StatusNotifierItem(
        title: title,
        icon: icon,
        onActivate: onActivate,
      );
      final menu = DbusMenu();
      await menu.setItems(menuItems);
      await client.registerObject(item);
      await client.registerObject(menu);
      final busName = 'org.kde.StatusNotifierItem-$pid-1';
      await client.requestName(busName);
      await _register(client, busName);
      final watcherChanges = client.nameOwnerChanged
          .where(
            (event) => event.name == _watcherName && event.newOwner != null,
          )
          .listen((_) => _register(client, busName).ignore());
      return StatusItem._(client, item, menu, watcherChanges, busName);
    } on Object {
      await client.close().catchError((_) {});
      return null;
    }
  }

  static Future<void> _register(DBusClient client, String busName) =>
      client.callMethod(
        destination: _watcherName,
        path: DBusObjectPath('/StatusNotifierWatcher'),
        interface: _watcherName,
        name: 'RegisterStatusNotifierItem',
        values: [DBusString(busName)],
        replySignature: DBusSignature(''),
      );

  Future<void> setMenu(List<TrayMenuItem> items) => _menu.setItems(items);

  Future<void> setTooltip(String text) => _item.setTooltip(text);

  Future<void> setIcon(TrayPixmap icon) => _item.setIcon(icon);

  Future<void> close() async {
    await _watcherChanges.cancel();
    await _client.releaseName(_busName);
    await _client.close();
  }
}
