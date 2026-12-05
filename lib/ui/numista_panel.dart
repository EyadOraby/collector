import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../data/numista.dart';
import '../main.dart';
import 'theme.dart';

/// Searches the Numista catalogue and hands back the entry the owner picks,
/// with its full details. Shown only when a Numista key is saved.
class NumistaSearch extends StatefulWidget {
  const NumistaSearch({
    super.key,
    required this.suggest,
    required this.onPicked,
    this.kind = '',
    this.year,
    this.autoSearch = false,
  });

  /// Search text from the piece's details, used when the box is empty.
  final String Function() suggest;
  final ValueChanged<NumistaDetails> onPicked;

  /// `coin` or `banknote`, to put matching results first.
  final String kind;

  /// The piece's year, to put types issued that year first.
  final int? year;

  /// Search straight away with the suggested text.
  final bool autoSearch;

  @override
  State<NumistaSearch> createState() => _NumistaSearchState();
}

class _NumistaSearchState extends State<NumistaSearch> {
  late final _query = TextEditingController(text: widget.suggest());
  List<NumistaMatch>? _results;
  bool _busy = false;
  int? _opening;
  String? _error;
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (widget.autoSearch && _query.text.trim().isNotEmpty) _search();
  }

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  Future<void> _search() async {
    final scope = AppScope.of(context);
    final key = scope.store.numistaKey;
    if (key == null) return;
    if (_query.text.trim().isEmpty) _query.text = widget.suggest();
    if (_query.text.trim().isEmpty) {
      setState(() => _error = 'Type a denomination and country to search.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final found = await scope.numista.search(
        _query.text,
        apiKey: key,
        kind: widget.kind,
        year: widget.year,
      );
      if (mounted) setState(() => _results = found);
    } on NumistaException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _pick(NumistaMatch m) async {
    final scope = AppScope.of(context);
    final key = scope.store.numistaKey;
    if (key == null) return;
    setState(() {
      _opening = m.id;
      _error = null;
    });
    try {
      final details = await scope.numista.details(m.id, apiKey: key);
      if (mounted) widget.onPicked(details);
    } on NumistaException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _opening = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final results = _results;
    return _Panel(
      title: 'Find it in Numista',
      children: [
        Text(
          'Link the piece to its catalogue entry to keep the issuer, years, '
          'composition, references and catalogue pictures with it.',
          style: text.bodyMedium?.copyWith(color: muted, height: 1.45),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _query,
          textInputAction: TextInputAction.search,
          onSubmitted: (_) => _search(),
          decoration: InputDecoration(
            labelText: 'Search the catalogue',
            hintText: 'e.g. 1 pound Egypt',
            suffixIcon: IconButton(
              tooltip: 'Search Numista',
              icon: const Icon(Icons.search),
              onPressed: _busy ? null : _search,
            ),
          ),
        ),
        if (_busy) ...[
          const SizedBox(height: 12),
          const LinearProgressIndicator(),
        ],
        if (_error != null) ...[
          const SizedBox(height: 10),
          Text(_error!, style: text.bodyMedium?.copyWith(color: felt)),
        ],
        if (results != null && results.isEmpty && !_busy) ...[
          const SizedBox(height: 10),
          Text(
            'No catalogue entries match. Try fewer words, or the '
            'denomination alone.',
            style: text.bodyMedium?.copyWith(color: muted),
          ),
        ],
        if (results != null && results.isNotEmpty) ...[
          const SizedBox(height: 8),
          for (final m in results)
            ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 4),
              leading: _Thumb(url: m.thumbnail, size: 44),
              title: Text(m.title),
              subtitle: Text(
                [
                  m.issuer,
                  m.years,
                  'N# ${m.id}',
                ].where((s) => s.isNotEmpty).join(' · '),
              ),
              trailing: _opening == m.id
                  ? const SizedBox.square(
                      dimension: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.link),
              onTap: _opening == null ? () => _pick(m) : null,
            ),
          const SizedBox(height: 4),
          Text(
            'Catalogue data from Numista.',
            style: text.bodySmall?.copyWith(color: muted),
          ),
        ],
      ],
    );
  }
}

/// A piece's Numista entry: catalogue pictures, the main facts and a link.
class NumistaCard extends StatelessWidget {
  const NumistaCard({super.key, required this.details, this.onUnlink});

  final NumistaDetails details;

  /// Shown as an Unlink button when set.
  final VoidCallback? onUnlink;

  @override
  Widget build(BuildContext context) {
    final n = details;
    final text = Theme.of(context).textTheme;
    // 8.5 rather than 8.50, 25 rather than 25.00.
    String plain(double v) =>
        v.toStringAsFixed(2).replaceFirst(RegExp(r'\.?0+$'), '');
    String grams(double v) => '${plain(v)} g';
    String mm(double v) => '${plain(v)} mm';
    final facts = [
      ('Issuer', n.issuer),
      ('Years', n.years),
      ('Value', n.value),
      ('Composition', n.composition),
      ('Weight', n.weight == null ? '' : grams(n.weight!)),
      ('Size', n.size == null ? '' : mm(n.size!)),
      ('References', ['N# ${n.id}', ...n.references].join(', ')),
    ].where((f) => f.$2.isNotEmpty);
    final pictures = [n.obverse, n.reverse].whereType<NumistaImage>().toList();
    final credits = {
      for (final p in pictures)
        if (p.copyright.isNotEmpty) p.copyright,
    };
    return _Panel(
      title: 'Numista catalogue',
      children: [
        Text(
          n.title,
          style: text.titleMedium?.copyWith(fontWeight: FontWeight.w600),
        ),
        if (pictures.isNotEmpty) ...[
          const SizedBox(height: 12),
          Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              for (final p in pictures)
                _Thumb(
                  url: p.thumbnail.isEmpty ? p.picture : p.thumbnail,
                  size: 96,
                ),
            ],
          ),
        ],
        const SizedBox(height: 10),
        for (final (label, value) in facts)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 110,
                  child: Text(
                    label,
                    style: text.bodyMedium?.copyWith(color: muted),
                  ),
                ),
                Expanded(child: Text(value, style: text.bodyMedium)),
              ],
            ),
          ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 4,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            OutlinedButton.icon(
              onPressed: () => launchUrl(
                Uri.parse(n.url),
                mode: LaunchMode.externalApplication,
              ),
              icon: const Icon(Icons.open_in_new, size: 18),
              label: const Text('View on Numista'),
            ),
            if (onUnlink != null)
              TextButton(onPressed: onUnlink, child: const Text('Unlink')),
          ],
        ),
        const SizedBox(height: 6),
        Text(
          credits.isEmpty
              ? 'Catalogue data from Numista.'
              : 'Catalogue data from Numista. Pictures: ${credits.join(', ')}.',
          style: text.bodySmall?.copyWith(color: muted),
        ),
      ],
    );
  }
}

class _Panel extends StatelessWidget {
  const _Panel({required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    // A Material, so the result tiles' ink shows on the card colour.
    return Material(
      color: card,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: const BorderSide(color: line),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: text.labelLarge?.copyWith(color: felt)),
            const SizedBox(height: 8),
            ...children,
          ],
        ),
      ),
    );
  }
}

/// A catalogue picture from numista.com; a plain tile when there is none or
/// it cannot load.
class _Thumb extends StatelessWidget {
  const _Thumb({required this.url, required this.size});

  final String url;
  final double size;

  @override
  Widget build(BuildContext context) {
    final blank = Container(
      width: size,
      height: size,
      color: line,
      child: Icon(Icons.image_outlined, color: muted, size: size * 0.4),
    );
    return ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: url.startsWith('https://')
          ? Image.network(
              url,
              width: size,
              height: size,
              fit: BoxFit.contain,
              // On the web, show the picture even though numista.com does
              // not allow it to be read as pixels.
              webHtmlElementStrategy: WebHtmlElementStrategy.fallback,
              errorBuilder: (_, _, _) => blank,
            )
          : blank,
    );
  }
}
