import 'package:flutter/material.dart';

import '../core/domain.dart';
import '../core/session.dart';
import 'widgets.dart';

class FieldSpec {
  final String key, label;
  final List<String>? options;
  final int lines;
  final bool requiredValue, numeric, decimal, toggle;
  final String? hint;
  const FieldSpec(
    this.key,
    this.label, {
    this.options,
    this.lines = 1,
    this.requiredValue = true,
    this.numeric = false,
    this.decimal = false,
    this.toggle = false,
    this.hint,
  });
}

class CommandForm extends StatefulWidget {
  final String title, action, button;
  final List<FieldSpec> fields;
  final Json initial, extra;
  final String? introduction;
  final Json Function(Json)? transform;
  final Future<void> Function(BuildContext, Json)? onSaved;
  const CommandForm({
    super.key,
    required this.title,
    required this.action,
    required this.fields,
    this.initial = const {},
    this.extra = const {},
    this.button = 'Save',
    this.introduction,
    this.transform,
    this.onSaved,
  });
  @override
  State<CommandForm> createState() => _CommandFormState();
}

class _CommandFormState extends State<CommandForm> {
  final form = GlobalKey<FormState>();
  final inputs = <String, TextEditingController>{};
  final values = <String, dynamic>{};
  @override
  void initState() {
    super.initState();
    for (final f in widget.fields) {
      final initial = widget.initial[f.key];
      if (f.toggle) {
        values[f.key] = initial == true;
      } else if (f.options != null) {
        values[f.key] = f.options!.contains('$initial')
            ? '$initial'
            : f.options!.first;
      } else {
        inputs[f.key] = TextEditingController(
          text: initial == null ? '' : '$initial',
        );
      }
    }
  }

  @override
  void dispose() {
    for (final c in inputs.values) c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = AppScope.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(widget.title)),
      body: PageBody(
        children: [
          PageHeading(widget.title),
          if (widget.introduction != null) Info(widget.introduction!),
          Form(
            key: form,
            child: Column(
              children: [
                for (final f in widget.fields)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 16),
                    child: f.toggle
                        ? SwitchListTile(
                            contentPadding: EdgeInsets.zero,
                            title: Text(f.label),
                            value: values[f.key] == true,
                            onChanged: (v) => setState(() => values[f.key] = v),
                          )
                        : f.options != null
                        ? DropdownButtonFormField<String>(
                            initialValue: '${values[f.key]}',
                            isExpanded: true,
                            decoration: InputDecoration(labelText: f.label),
                            items: f.options!
                                .map(
                                  (x) => DropdownMenuItem(
                                    value: x,
                                    child: Text(label(x)),
                                  ),
                                )
                                .toList(),
                            onChanged: (v) => values[f.key] = v,
                          )
                        : TextFormField(
                            controller: inputs[f.key],
                            maxLines: f.lines,
                            maxLength: f.lines > 1 ? 4000 : null,
                            keyboardType: f.numeric || f.decimal
                                ? const TextInputType.numberWithOptions(
                                    decimal: true,
                                    signed: true,
                                  )
                                : TextInputType.text,
                            decoration: InputDecoration(
                              labelText: f.label,
                              helperText: f.hint,
                            ),
                            validator: (s) {
                              if (f.requiredValue &&
                                  (s?.trim().isEmpty ?? true))
                                return 'This field is required.';
                              if ((s ?? '').isNotEmpty &&
                                  f.numeric &&
                                  int.tryParse(s!) == null)
                                return 'Enter a whole number.';
                              if ((s ?? '').isNotEmpty &&
                                  f.decimal &&
                                  double.tryParse(s!) == null)
                                return 'Enter a valid number.';
                              return null;
                            },
                          ),
                  ),
              ],
            ),
          ),
          TaskButton(
            label: widget.button,
            task: (id) async {
              if (!form.currentState!.validate()) return;
              Json data = {
                ...widget.extra,
                ...values,
                for (final e in inputs.entries) e.key: e.value.text.trim(),
              };
              for (final f in widget.fields) {
                if (f.numeric && data[f.key] != '')
                  data[f.key] = int.parse('${data[f.key]}');
                if (f.decimal && data[f.key] != '')
                  data[f.key] = double.parse('${data[f.key]}');
                if (!f.requiredValue && data[f.key] == '') data[f.key] = null;
              }
              if (widget.transform != null) data = widget.transform!(data);
              final result = object(
                await c.api.command(widget.action, data, requestId: id),
              );
              c.changed();
              if (context.mounted) {
                if (widget.onSaved != null) {
                  await widget.onSaved!(context, result);
                } else {
                  Navigator.pop(context, result);
                  c.tell('Saved.');
                }
              }
            },
          ),
        ],
      ),
    );
  }
}

Future<void> runCommand(
  BuildContext context,
  String action,
  Json data, {
  String? reasonTitle,
  String? detail,
}) async {
  final c = AppScope.of(context);
  final reason = reasonTitle == null
      ? null
      : await reasonDialog(context, reasonTitle, explanation: detail ?? '');
  if (reasonTitle != null && reason == null) return;
  try {
    await c.api.command(action, {
      ...data,
      if (reason != null) 'reason': reason,
    });
    c.changed();
    c.tell('Updated.');
  } catch (e) {
    c.tell(friendlyError(e));
  }
}

Widget reportButton(BuildContext context, String type, String id) =>
    OutlinedButton.icon(
      icon: const Icon(Icons.flag_outlined),
      label: const Text('Report an issue'),
      onPressed: () => openPage<void>(
        context,
        CommandForm(
          title: 'Report an issue',
          action: 'report',
          extra: {'entity_type': type, 'entity_id': id},
          fields: const [
            FieldSpec('category', 'Issue category'),
            FieldSpec('explanation', 'Explain what happened', lines: 5),
          ],
          button: 'Submit report',
          onSaved: (context, result) async {
            await Navigator.of(context).pushReplacement(
              MaterialPageRoute<void>(
                builder: (_) => ReportDetail(id: '${result['id']}'),
              ),
            );
          },
        ),
      ),
    );

class ReportDetail extends StatelessWidget {
  final String id;
  const ReportDetail({super.key, required this.id});
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Report status')),
    body: QueryView(
      action: 'case',
      data: {'id': id},
      builder: (context, value) {
        final r = object(value);
        return PageBody(
          children: [
            StatusPill(r['status']),
            Facts({
              'Category': r['category'],
              'Submitted': dateTimeText(r['created_at']),
              'Your report': r['explanation'],
              'Resolution': r['resolution'],
            }),
            for (final e in records(r['events']))
              ListTile(
                title: Text(stateText('${e['action']}')),
                subtitle: Text(
                  '${e['note']}\n${dateTimeText(e['created_at'])}',
                ),
              ),
            EvidencePanel(
              type: 'case',
              id: id,
              files: records(r['files']),
              editable: ['open', 'investigating'].contains(r['status']),
            ),
          ],
        );
      },
    ),
  );
}
