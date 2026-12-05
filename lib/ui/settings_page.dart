import 'package:file_selector/file_selector.dart';
import 'package:material_ui/material_ui.dart';

import '../data/identifier.dart';
import '../data/store.dart';
import '../export/save_file.dart';
import '../main.dart';
import 'theme.dart';

class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final store = AppScope.of(context).store;
    void toast(String message) =>
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(message)));
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final fields = store.publicFields;
        final count = store.entries.length;
        return Scaffold(
          appBar: AppBar(title: const Text('Settings')),
          body: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 640),
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 40),
                children: [
                  _KeyForm(
                    title: 'Identify from photos',
                    about:
                        'Scanning uses Claude (${Identifier.model}) with your '
                        'own Anthropic API key. The key stays on this device '
                        'and is only ever sent to api.anthropic.com.',
                    label: 'Anthropic API key',
                    saved: store.apiKey != null,
                    onSave: store.setApiKey,
                    onSaved: toast,
                  ),
                  const _Divider(),
                  _KeyForm(
                    title: 'Catalogue details from Numista',
                    about:
                        'With your own Numista API key, identified pieces are '
                        'looked up in the Numista catalogue so you can link '
                        'them and keep the issuer, years, composition, '
                        'references and pictures. Request a key at '
                        'numista.com/api with your Numista account. It stays '
                        'on this device and is only ever sent to '
                        'api.numista.com.',
                    label: 'Numista API key',
                    saved: store.numistaKey != null,
                    onSave: store.setNumistaKey,
                    onSaved: toast,
                  ),
                  const _Divider(),
                  const _Heading('Public gallery'),
                  const _About(
                    'Exports collection.json for the gallery on the '
                    'portfolio, where anyone can browse the pieces on a world '
                    'map. Country, denomination and kind are always shown. '
                    'Choose what else to show; your notes and keys are never '
                    'included.',
                  ),
                  const SizedBox(height: 4),
                  for (final f in PublicField.values)
                    CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      controlAffinity: ListTileControlAffinity.leading,
                      title: Text(f.label),
                      value: fields.contains(f),
                      onChanged: (on) => store.setPublicFields(
                        on == true ? {...fields, f} : ({...fields}..remove(f)),
                      ),
                    ),
                  const SizedBox(height: 8),
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: OutlinedButton.icon(
                      onPressed: count == 0
                          ? null
                          : () async {
                              try {
                                await saveTextFile(
                                  'collection.json',
                                  store.exportPublic(fields),
                                );
                              } catch (e) {
                                toast('Could not export: $e');
                              }
                            },
                      icon: const Icon(Icons.public),
                      label: Text(
                        'Export $count ${count == 1 ? 'piece' : 'pieces'} '
                        'for the gallery',
                      ),
                    ),
                  ),
                  const _Divider(),
                  const _Heading('Back up'),
                  const _About(
                    'Saves everything, notes and Numista details included, as '
                    'collector-backup.json. Keep it private and use it to '
                    'move the collection to another device.',
                  ),
                  const SizedBox(height: 12),
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: OutlinedButton.icon(
                      onPressed: count == 0
                          ? null
                          : () async {
                              try {
                                await saveTextFile(
                                  'collector-backup.json',
                                  store.exportBackup(),
                                );
                              } catch (e) {
                                toast('Could not back up: $e');
                              }
                            },
                      icon: const Icon(Icons.ios_share),
                      label: Text('Back up $count pieces'),
                    ),
                  ),
                  const _Divider(),
                  const _Heading('Import'),
                  const _About(
                    'Adds the pieces from a backup, for example from another '
                    'phone. Pieces you already have are skipped.',
                  ),
                  const SizedBox(height: 12),
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: OutlinedButton.icon(
                      onPressed: () async {
                        final file = await openFile(
                          acceptedTypeGroups: const [
                            XTypeGroup(
                              label: 'Collector backup',
                              extensions: ['json'],
                              mimeTypes: ['application/json'],
                            ),
                          ],
                        );
                        if (file == null) return;
                        try {
                          final added = await store.importJson(
                            await file.readAsString(),
                          );
                          toast(
                            added == 0
                                ? 'Nothing new to add'
                                : 'Added $added ${added == 1 ? 'piece' : 'pieces'}',
                          );
                        } on FormatException catch (e) {
                          toast(e.message);
                        }
                      },
                      icon: const Icon(Icons.file_open_outlined),
                      label: const Text('Import a collection'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Saves or removes one API key, which stays on the device.
class _KeyForm extends StatefulWidget {
  const _KeyForm({
    required this.title,
    required this.about,
    required this.label,
    required this.saved,
    required this.onSave,
    required this.onSaved,
  });

  final String title;
  final String about;
  final String label;
  final bool saved;
  final Future<void> Function(String? key) onSave;
  final ValueChanged<String> onSaved;

  @override
  State<_KeyForm> createState() => _KeyFormState();
}

class _KeyFormState extends State<_KeyForm> {
  final _key = TextEditingController();
  bool _show = false;

  @override
  void dispose() {
    _key.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Heading(widget.title),
        _About(widget.about),
        const SizedBox(height: 14),
        if (widget.saved)
          Row(
            children: [
              const Icon(Icons.check_circle, color: felt),
              const SizedBox(width: 8),
              const Expanded(child: Text('A key is saved on this device.')),
              TextButton(
                onPressed: () async {
                  await widget.onSave(null);
                  widget.onSaved('Key removed');
                },
                child: const Text('Remove'),
              ),
            ],
          )
        else ...[
          TextField(
            controller: _key,
            obscureText: !_show,
            autocorrect: false,
            enableSuggestions: false,
            decoration: InputDecoration(
              labelText: widget.label,
              suffixIcon: IconButton(
                tooltip: _show ? 'Hide' : 'Show',
                icon: Icon(_show ? Icons.visibility_off : Icons.visibility),
                onPressed: () => setState(() => _show = !_show),
              ),
            ),
          ),
          const SizedBox(height: 10),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: FilledButton(
              onPressed: () async {
                if (_key.text.trim().isEmpty) return;
                await widget.onSave(_key.text);
                _key.clear();
                widget.onSaved('Key saved on this device');
              },
              child: const Text('Save key'),
            ),
          ),
        ],
      ],
    );
  }
}

class _Heading extends StatelessWidget {
  const _Heading(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 6),
    child: Text(
      text,
      style: Theme.of(context).textTheme.titleMedium
          ?.copyWith(fontWeight: FontWeight.w700),
    ),
  );
}

class _About extends StatelessWidget {
  const _About(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Text(
    text,
    style: Theme.of(context).textTheme.bodyMedium
        ?.copyWith(color: muted, height: 1.45),
  );
}

class _Divider extends StatelessWidget {
  const _Divider();

  @override
  Widget build(BuildContext context) => const Padding(
    padding: EdgeInsets.only(top: 28, bottom: 20),
    child: Divider(color: line),
  );
}
