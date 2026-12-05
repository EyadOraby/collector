import 'package:material_ui/material_ui.dart';

import 'data/identifier.dart';
import 'data/numista.dart';
import 'data/store.dart';
import 'ui/home_page.dart';
import 'ui/theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final storage = await HiveStorage.open();
  runApp(CollectorApp(store: CollectionStore(storage)));
}

/// Shared objects for every screen.
class AppScope extends InheritedWidget {
  const AppScope({
    super.key,
    required this.store,
    required this.identifier,
    required this.numista,
    required super.child,
  });

  final CollectionStore store;
  final Identifier identifier;
  final NumistaClient numista;

  static AppScope of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AppScope>()!;

  @override
  bool updateShouldNotify(AppScope old) =>
      store != old.store ||
      identifier != old.identifier ||
      numista != old.numista;
}

class CollectorApp extends StatelessWidget {
  const CollectorApp({
    super.key,
    required this.store,
    this.identifier,
    this.numista,
  });

  final CollectionStore store;
  final Identifier? identifier;
  final NumistaClient? numista;

  @override
  Widget build(BuildContext context) {
    return AppScope(
      store: store,
      identifier: identifier ?? Identifier(),
      numista: numista ?? NumistaClient(),
      child: MaterialApp(
        title: 'Collector',
        debugShowCheckedModeBanner: false,
        theme: buildTheme(),
        home: const HomePage(),
      ),
    );
  }
}
