import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../core/domain.dart';
import '../core/session.dart';
import 'presentation.dart';
export 'presentation.dart';

Future<T?> openPage<T>(BuildContext context, Widget page) =>
    Navigator.of(context).push<T>(MaterialPageRoute<T>(builder: (_) => page));

class PageBody extends StatelessWidget {
  final List<Widget> children;
  final EdgeInsets padding;
  const PageBody({
    super.key,
    required this.children,
    this.padding = const EdgeInsets.all(20),
  });
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) => SingleChildScrollView(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: padding,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final child in children)
                Padding(
                  padding: const EdgeInsets.only(bottom: 16),
                  child: child,
                ),
            ],
          ),
        ),
      ),
    ),
  );
}

class Info extends StatelessWidget {
  final String text;
  final bool warning;
  const Info(this.text, {super.key, this.warning = false});
  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final foreground = warning ? c.onErrorContainer : c.onSecondaryContainer;
    return Semantics(
      liveRegion: warning,
      child: Card(
        color: warning ? c.errorContainer : c.secondaryContainer,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                warning ? Icons.error_outline : Icons.info_outline,
                color: foreground,
                size: 22,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  text,
                  style: Theme.of(context).textTheme.bodyMedium
                      ?.copyWith(color: foreground),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class StatusPill extends StatelessWidget {
  final dynamic status;
  const StatusPill(this.status, {super.key});
  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final failure = [
      'cancelled',
      'declined',
      'rejected',
      'failed',
      'suspended',
      'reversed',
      'unknown',
    ].contains(status);
    return Align(
      alignment: Alignment.centerLeft,
      child: Chip(
        side: BorderSide.none,
        backgroundColor: failure ? c.errorContainer : c.primaryContainer,
        label: Text(
          stateText('$status'),
          style: TextStyle(
            color: failure ? c.onErrorContainer : c.onPrimaryContainer,
            fontWeight: FontWeight.w600,
          ),
        ),
        visualDensity: VisualDensity.compact,
      ),
    );
  }
}

class Facts extends StatelessWidget {
  final Map<String, dynamic> values;
  const Facts(this.values, {super.key});
  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final entry in values.entries)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  entry.key,
                  style: t.textTheme.labelMedium?.copyWith(
                    color: t.colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 4),
                SelectableText(
                  '${entry.value ?? '—'}',
                  style: t.textTheme.bodyLarge,
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class QueryView extends StatefulWidget {
  final String action;
  final Json data;
  final Widget Function(BuildContext, dynamic) builder;
  const QueryView({
    super.key,
    required this.action,
    this.data = const {},
    required this.builder,
  });
  @override
  State<QueryView> createState() => _QueryViewState();
}

class _QueryViewState extends State<QueryView> {
  AppController? controller;
  Future<dynamic>? query;
  int revision = -1;
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final c = AppScope.of(context);
    controller = c;
    if (revision != c.revision) {
      revision = c.revision;
      query = c.api.read(widget.action, widget.data);
    }
  }

  @override
  void didUpdateWidget(covariant QueryView old) {
    super.didUpdateWidget(old);
    if (widget.action != old.action ||
        jsonEncode(widget.data) != jsonEncode(old.data))
      query = controller!.api.read(widget.action, widget.data);
  }

  void retry() =>
      setState(() => query = controller!.api.read(widget.action, widget.data));
  @override
  Widget build(BuildContext context) => FutureBuilder<dynamic>(
    future: query,
    builder: (context, state) {
      if (state.connectionState == ConnectionState.waiting && !state.hasData)
        return const Center(
          child: Padding(
            padding: EdgeInsets.all(40),
            child: CircularProgressIndicator(),
          ),
        );
      if (state.hasError)
        return PageBody(
          children: [
            Info(friendlyError(state.error!), warning: true),
            FilledButton.icon(
              onPressed: retry,
              icon: const Icon(Icons.refresh),
              label: const Text('Retry'),
            ),
          ],
        );
      return widget.builder(context, state.data);
    },
  );
}

class PagedRecords extends StatefulWidget {
  final String action;
  final Json data;
  final Widget Function(BuildContext, Json) tile;
  final String empty, emptyTitle;
  final IconData emptyIcon;
  final Widget? emptyAction;
  const PagedRecords({
    super.key,
    required this.action,
    this.data = const {},
    required this.tile,
    this.empty = 'Your records will appear here when there is activity.',
    this.emptyTitle = 'Nothing here yet',
    this.emptyIcon = Icons.inbox_outlined,
    this.emptyAction,
  });
  @override
  State<PagedRecords> createState() => _PagedRecordsState();
}

class _PagedRecordsState extends State<PagedRecords> {
  int page = 0;
  @override
  void didUpdateWidget(covariant PagedRecords old) {
    super.didUpdateWidget(old);
    if (old.action != widget.action ||
        jsonEncode(old.data) != jsonEncode(widget.data))
      page = 0;
  }

  @override
  Widget build(BuildContext context) => QueryView(
    action: widget.action,
    data: {...widget.data, 'limit': 20, 'offset': page * 20},
    builder: (context, value) {
      final rows = records(value);
      return PageBody(
        children: [
          if (rows.isEmpty)
            EmptyState(
              title: widget.emptyTitle,
              message: widget.empty,
              icon: widget.emptyIcon,
              action: widget.emptyAction,
            ),
          for (final row in rows) widget.tile(context, row),
          if (page > 0 || rows.length == 20)
            Wrap(
              spacing: 12,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                if (page > 0)
                  OutlinedButton(
                    onPressed: () => setState(() => page--),
                    child: const Text('Previous'),
                  ),
                if (rows.length == 20)
                  OutlinedButton(
                    onPressed: () => setState(() => page++),
                    child: const Text('Next'),
                  ),
                Text('Page ${page + 1}'),
              ],
            ),
        ],
      );
    },
  );
}

class TaskButton extends StatefulWidget {
  final String label;
  final Future<void> Function(String) task;
  final bool enabled;
  final bool destructive;
  final bool outlined;
  const TaskButton({
    super.key,
    required this.label,
    required this.task,
    this.enabled = true,
    this.destructive = false,
    this.outlined = false,
  });
  @override
  State<TaskButton> createState() => _TaskButtonState();
}

class _TaskButtonState extends State<TaskButton> {
  bool busy = false;
  String? error;
  String requestId = newId();
  Widget _taskControl({required VoidCallback? onPressed, required Widget child, ButtonStyle? style}) => widget.outlined
    ? OutlinedButton(onPressed: onPressed, style: style, child: child)
    : FilledButton(onPressed: onPressed, style: style, child: child);
  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      _taskControl(
        onPressed: !widget.enabled || busy
            ? null
            : () async {
                if (busy || !widget.enabled) return;
                setState(() {
                  busy = true;
                  error = null;
                });
                try {
                  await widget.task(requestId);
                  requestId = newId();
                } catch (e) {
                  if (mounted) setState(() => error = friendlyError(e));
                } finally {
                  if (mounted) setState(() => busy = false);
                }
              },
        style: widget.destructive
            ? FilledButton.styleFrom(
                backgroundColor: Theme.of(context).colorScheme.error,
              )
            : null,
        child: busy
            ? const SizedBox(
                width: 22,
                height: 22,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : Text(widget.label),
      ),
      if (error != null)
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Info(error!, warning: true),
        ),
    ],
  );
}

Future<String?> reasonDialog(
  BuildContext context,
  String title, {
  String explanation = '',
  String button = 'Continue',
  int minimum = 5,
}) => showDialog<String>(
  context: context,
  builder: (_) => _ReasonDialog(
    title: title,
    explanation: explanation,
    button: button,
    minimum: minimum,
  ),
);

class _ReasonDialog extends StatefulWidget {
  final String title;
  final String explanation;
  final String button;
  final int minimum;

  const _ReasonDialog({
    required this.title,
    required this.explanation,
    required this.button,
    required this.minimum,
  });

  @override
  State<_ReasonDialog> createState() => _ReasonDialogState();
}

class _ReasonDialogState extends State<_ReasonDialog> {
  final TextEditingController input = TextEditingController();
  String? error;

  @override
  void dispose() {
    input.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.title),
    content: SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (widget.explanation.isNotEmpty) Text(widget.explanation),
          TextField(
            controller: input,
            maxLines: 4,
            maxLength: 2000,
            decoration: InputDecoration(
              labelText: 'Reason',
              errorText: error,
            ),
          ),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () {
          FocusManager.instance.primaryFocus?.unfocus();
          Navigator.pop(context);
        },
        child: const Text('Back'),
      ),
      FilledButton(
        onPressed: () {
          final text = input.text.trim();
          if (text.length < widget.minimum) {
            setState(
              () => error = 'Enter at least ${widget.minimum} characters.',
            );
            return;
          }
          FocusManager.instance.primaryFocus?.unfocus();
          Navigator.pop(context, text);
        },
        child: Text(widget.button),
      ),
    ],
  );
}

Future<bool> confirmDialog(BuildContext context, String title, String detail) =>
    showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: Text(detail),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Back'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Confirm'),
          ),
        ],
      ),
    ).then((v) => v ?? false);
Future<DateTime?> pickMoment(BuildContext context, {DateTime? initial}) async {
  final now = karachiNow();
  final start =
      initial?.toUtc().add(const Duration(hours: 5)) ??
      now.add(const Duration(hours: 1));
  final day = await showDatePicker(
    context: context,
    initialDate: start,
    firstDate: DateTime(now.year, now.month, now.day),
    lastDate: DateTime(now.year + 1, now.month, now.day),
  );
  if (day == null || !context.mounted) return null;
  final time = await showTimePicker(
    context: context,
    initialTime: TimeOfDay(hour: start.hour, minute: start.minute),
  );
  return time == null ? null : pickerToUtc(day, time.hour, time.minute);
}

class IntervalPicker extends StatefulWidget {
  final void Function(DateTime, DateTime) onChanged;
  const IntervalPicker({super.key, required this.onChanged});
  @override
  State<IntervalPicker> createState() => _IntervalPickerState();
}

class _IntervalPickerState extends State<IntervalPicker> {
  DateTime start = DateTime.now().toUtc().add(const Duration(hours: 1));
  DateTime end = DateTime.now().toUtc().add(const Duration(hours: 2));
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) widget.onChanged(start, end);
    });
  }

  @override
  Widget build(BuildContext context) => Column(
    children: [
      ListTile(
        title: const Text('Start · Pakistan time'),
        subtitle: Text(dateTimeText(start.toIso8601String())),
        trailing: const Icon(Icons.edit_calendar),
        onTap: () async {
          final v = await pickMoment(context, initial: start);
          if (v != null && mounted)
            setState(() {
              start = v;
              if (!end.isAfter(start))
                end = start.add(const Duration(hours: 1));
              widget.onChanged(start, end);
            });
        },
      ),
      ListTile(
        title: const Text('End · Pakistan time'),
        subtitle: Text(dateTimeText(end.toIso8601String())),
        trailing: const Icon(Icons.edit_calendar),
        onTap: () async {
          final v = await pickMoment(context, initial: end);
          if (v != null && mounted)
            setState(() {
              end = v;
              widget.onChanged(start, end);
            });
        },
      ),
      if (!end.isAfter(start))
        const Info('End must follow start.', warning: true),
    ],
  );
}

Future<void> saveJson(String filename, dynamic value) async {
  await FilePicker.saveFile(
    dialogTitle: 'Save your data',
    fileName: filename,
    type: FileType.custom,
    allowedExtensions: ['json'],
    bytes: Uint8List.fromList(
      utf8.encode(const JsonEncoder.withIndent('  ').convert(value)),
    ),
  );
}

class EvidencePanel extends StatefulWidget {
  final String type, id;
  final List<Json> files;
  final List<String> categories;
  final bool editable;
  final String? purpose;
  const EvidencePanel({
    super.key,
    required this.type,
    required this.id,
    this.files = const [],
    this.categories = const ['supporting'],
    this.editable = true,
    this.purpose,
  });
  @override
  State<EvidencePanel> createState() => _EvidencePanelState();
}

class _EvidencePanelState extends State<EvidencePanel> {
  String category = '';
  bool consent = false;
  @override
  void initState() {
    super.initState();
    category = widget.categories.first;
  }

  @override
  Widget build(BuildContext context) {
    final c = AppScope.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Evidence', style: Theme.of(context).textTheme.titleLarge),
        for (final f in widget.files.where(
          (f) =>
              (f['superseded_at'] == null || widget.purpose != null) &&
              f['removed_at'] == null,
        ))
          Card(
            child: ListTile(
              title: Text('${label(f['category'])} · ${label(f['mime_type'])}'),
              subtitle: Text(
                '${(whole(f['size_bytes']) / 1024).ceil()} KB · ${label(f['scan_status'])}',
              ),
              onTap: () => openPage<void>(
                context,
                FilePage(file: f, purpose: widget.purpose),
              ),
              trailing: widget.editable
                  ? IconButton(
                      tooltip: 'Remove this file',
                      icon: const Icon(Icons.delete_outline),
                      onPressed: () async {
                        if (await confirmDialog(
                          context,
                          'Remove evidence?',
                          'This removes the attachment from the draft. Retention rules may preserve previous evidence for review.',
                        )) {
                          await c.api.command('remove_file', {'id': f['id']});
                          c.changed();
                        }
                      },
                    )
                  : null,
            ),
          ),
        if (widget.editable) ...[
          DropdownButtonFormField<String>(
            initialValue: category,
            decoration: const InputDecoration(labelText: 'Document category'),
            items: widget.categories
                .map((x) => DropdownMenuItem(value: x, child: Text(label(x))))
                .toList(),
            onChanged: (v) => setState(() => category = v!),
          ),
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            value: consent,
            onChanged: (v) => setState(() => consent = v!),
            title: const Text(
              'I consent to private verification and confirm that I may submit this evidence.',
            ),
          ),
          TaskButton(
            label: 'Choose and upload · up to 10 MB',
            enabled: consent,
            task: (_) async {
              final file = await FilePicker.pickFile(
                type: FileType.custom,
                allowedExtensions: widget.type == 'listing'
                    ? ['jpg', 'jpeg', 'png']
                    : ['jpg', 'jpeg', 'png', 'pdf'],
              );
              if (file == null) return;
              final buffer = BytesBuilder();
              await for (final chunk in file.readAsByteStream()) {
                if (buffer.length + chunk.length > 10 * 1024 * 1024)
                  throw const FormatException('Choose a file up to 10 MB.');
                buffer.add(chunk);
              }
              final bytes = buffer.takeBytes();
              final mime = switch (file.extension?.toLowerCase()) {
                'pdf' => 'application/pdf',
                'png' => 'image/png',
                _ => 'image/jpeg',
              };
              await c.api.upload(
                bytes,
                mime,
                widget.type,
                widget.id,
                category,
                consent: consent,
              );
              c.changed();
              c.tell('Evidence uploaded.');
            },
          ),
        ],
      ],
    );
  }
}

class FilePage extends StatelessWidget {
  final Json file;
  final String? purpose;
  const FilePage({super.key, required this.file, this.purpose});
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(label(file['category']))),
    body: FutureBuilder<Json>(
      future: AppScope.of(context).api.edge('files', {
        'id': file['id'],
        if (purpose != null) 'purpose': purpose,
      }),
      builder: (context, s) {
        if (s.hasError)
          return PageBody(
            children: [Info(friendlyError(s.error!), warning: true)],
          );
        if (!s.hasData) return const Center(child: CircularProgressIndicator());
        final url = '${s.data!['url']}';
        if (file['mime_type'] == 'application/pdf') return PrivatePdf(url: url);
        return InteractiveViewer(
          child: Center(
            child: Image.network(
              url,
              errorBuilder: (_, e, st) =>
                  const Info('The signed preview expired. Reopen this file.'),
            ),
          ),
        );
      },
    ),
  );
}

class PrivatePdf extends StatefulWidget {
  final String url;
  const PrivatePdf({super.key, required this.url});
  @override
  State<PrivatePdf> createState() => _PrivatePdfState();
}

class _PrivatePdfState extends State<PrivatePdf> {
  // Android WebView does not render PDF natively. Download through the private signed URL;
  // no third-party document viewer receives private evidence.
  @override
  Widget build(BuildContext context) => PageBody(
    children: [
      const Info(
        'Private PDF evidence can be saved to a location you choose. The download link expires after one minute.',
      ),
      TaskButton(
        label: 'Save PDF securely',
        task: (_) async {
          final uri = Uri.parse(widget.url);
          if (uri.scheme != 'https')
            throw const FormatException('A secure document URL is required.');
          // The server returns authenticated Storage downloads, not arbitrary URLs.
          final bytes = await AppScope.of(context).api.downloadEvidence(uri);
          await FilePicker.saveFile(
            fileName: 'Park_N_Charge_Evidence.pdf',
            type: FileType.custom,
            allowedExtensions: ['pdf'],
            bytes: bytes,
          );
        },
      ),
    ],
  );
}

class SafeWebPage extends StatefulWidget {
  final Uri uri;
  const SafeWebPage({super.key, required this.uri});
  @override
  State<SafeWebPage> createState() => _SafeWebPageState();
}

class _SafeWebPageState extends State<SafeWebPage> {
  late WebViewController web;
  @override
  void initState() {
    super.initState();
    web = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.disabled)
      ..setNavigationDelegate(
        NavigationDelegate(
          onNavigationRequest: (r) =>
              Uri.parse(r.url).scheme == 'https' &&
                  Uri.parse(r.url).host == widget.uri.host
              ? NavigationDecision.navigate
              : NavigationDecision.prevent,
        ),
      )
      ..loadRequest(widget.uri);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Park N Charge')),
    body: WebViewWidget(controller: web),
  );
}
