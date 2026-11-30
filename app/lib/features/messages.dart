import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../core/domain.dart';
import '../core/l10n.dart';
import '../core/session.dart';
import '../core/theme.dart';
import '../shared/consumer.dart';
import '../shared/forms.dart';
import '../shared/widgets.dart';
import 'account.dart';
import 'admin.dart';
import 'bookings.dart';
import 'payments.dart';
import 'provider.dart';

class InboxPage extends StatelessWidget {
  const InboxPage({super.key});
  @override
  Widget build(BuildContext context) => PagedRecords(
    action: 'conversations',
    emptyTitle: 'No active booking chats',
    emptyIcon: Icons.chat_bubble_outline_rounded,
    empty:
        'A private temporary chat opens automatically once a booking is confirmed and closes when the booking ends.',
    tile: (context, t) => Card(
      child: ListTile(
        title: Text('${t['other_name']}'),
        subtitle: Text(
          '${object(t['last_message'])['body'] ?? 'Start the conversation'}',
        ),
        leading: const Icon(Icons.chat_bubble_outline_rounded),
        trailing: const Icon(Icons.chevron_right_rounded, size: 18),
        onTap: () => openPage<void>(
          context,
          ChatPage(
            id: '${t['id']}',
            bookingId: t['booking_id']?.toString(),
            peerName: '${t['other_name'] ?? ''}',
          ),
        ),
      ),
    ),
  );
}

class ChatPage extends StatefulWidget {
  final String id;
  final String? bookingId;
  final String? peerName;

  const ChatPage({
    super.key,
    required this.id,
    this.bookingId,
    this.peerName,
  });

  @override
  State<ChatPage> createState() => _ChatPageState();
}

class _ChatPageState extends State<ChatPage> {
  final input = TextEditingController();
  int page = 0;
  bool _closedByServer = false;
  bool _sending = false;
  String? _sendError;
  Future<dynamic>? _messagesFuture;
  int _loadedRevision = -1;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final c = AppScope.of(context);
    if (_loadedRevision != c.revision) {
      _loadedRevision = c.revision;
      _reload(c);
    }
  }

  void _reload(AppController c) {
    _messagesFuture = c.api.read('messages', {
      'id': widget.id,
      'limit': 50,
      'offset': page * 50,
    });
  }

  bool _isClosedError(Object error) {
    final text = '$error';
    return text.contains('CHAT_CLOSED') ||
        text.contains('CHAT_NOT_ACTIVE') ||
        text.contains('no longer accessible') ||
        text.contains('chat is closed');
  }

  Future<void> _send(AppController c) async {
    if (_sending) return;
    final body = input.text.trim();
    if (body.isEmpty) {
      setState(() => _sendError = 'Enter your message.');
      return;
    }
    setState(() {
      _sending = true;
      _sendError = null;
    });
    try {
      await c.api.command('send_message', {
        'conversation_id': widget.id,
        'body': body,
      });
      input.clear();
      if (mounted) {
        setState(() {
          page = 0;
          _reload(c);
        });
      }
      c.changed();
    } catch (e) {
      if (_isClosedError(e) && mounted) {
        setState(() => _closedByServer = true);
      } else if (mounted) {
        setState(() => _sendError = friendlyError(e));
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  void dispose() {
    input.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = AppScope.of(context);
    final l10n = PncStrings.of(context);
    final t = Theme.of(context);
    final colors = t.colorScheme;
    final accent = PncAccentTheme.of(context);

    final isDark = t.brightness == Brightness.dark;
    return Scaffold(
      backgroundColor: isDark ? PncPalette.darkCanvas : Colors.white,
      appBar: AppBar(
        backgroundColor: isDark ? PncPalette.darkSurface : Colors.white,
        centerTitle: false,
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(0.75),
          child: Container(height: 0.75, color: accent.hairline),
        ),
        title: Row(
          children: [
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: colors.primary,
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.directions_car_rounded,
                size: 18,
                color: Colors.white,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    widget.peerName != null && widget.peerName!.isNotEmpty
                        ? widget.peerName!
                        : l10n.bookingChatTitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: t.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  if (widget.bookingId != null)
                    Text(
                      'Booking #${identifier(widget.bookingId)}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: t.textTheme.bodySmall?.copyWith(fontSize: 11.5),
                    ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          if (widget.bookingId != null)
            IconButton(
              tooltip: 'Booking details',
              onPressed: () => openPage<void>(
                context,
                BookingPage(id: widget.bookingId!),
              ),
              icon: const Icon(Icons.receipt_long_outlined, size: 21),
            ),
          IconButton(
            tooltip: 'Refresh messages',
            onPressed: () => setState(() => _reload(c)),
            icon: const Icon(Icons.refresh_rounded, size: 21),
          ),
        ],
      ),
      body: FutureBuilder<dynamic>(
        future: _messagesFuture,
        builder: (context, state) {
          final closed =
              _closedByServer ||
              (state.hasError && _isClosedError(state.error!));
          if (closed) {
            return PageBody(
              children: [
                EmptyState(
                  title: l10n.chatClosedTitle,
                  message: l10n.chatClosedBody,
                  icon: Icons.lock_outline_rounded,
                  action: Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    alignment: WrapAlignment.center,
                    children: [
                      if (widget.bookingId != null)
                        reportButton(context, 'booking', widget.bookingId!),
                      OutlinedButton(
                        onPressed: () => openPage<void>(
                          context,
                          Scaffold(
                            appBar: AppBar(
                              title: Text(l10n.menuBookingHistory),
                            ),
                            body: const BookingsPage(),
                          ),
                        ),
                        child: Text(l10n.menuBookingHistory),
                      ),
                    ],
                  ),
                ),
              ],
            );
          }

          if (state.connectionState == ConnectionState.waiting &&
              !state.hasData) {
            return const Center(child: CupertinoActivityIndicator());
          }
          if (state.hasError) {
            return PageBody(
              children: [
                Info(friendlyError(state.error!), warning: true),
                FilledButton.icon(
                  onPressed: () => setState(() => _reload(c)),
                  icon: const Icon(Icons.refresh_rounded, size: 18),
                  label: Text(l10n.retry),
                ),
              ],
            );
          }

          final messages = records(state.data);
          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 9,
                  ),
                  decoration: BoxDecoration(
                    color: colors.primaryContainer,
                    borderRadius: BorderRadius.circular(PncRadius.control),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.lock_clock_outlined,
                        size: 16,
                        color: colors.onPrimaryContainer,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          l10n.tempChatNotice,
                          style: t.textTheme.bodySmall?.copyWith(
                            color: colors.onPrimaryContainer,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                  children: [
                    if (messages.length == 50 || page > 0)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: Wrap(
                          spacing: 8,
                          alignment: WrapAlignment.center,
                          children: [
                            if (messages.length == 50)
                              OutlinedButton(
                                onPressed: () => setState(() {
                                  page++;
                                  _reload(c);
                                }),
                                child: const Text('Earlier messages'),
                              ),
                            if (page > 0)
                              OutlinedButton(
                                onPressed: () => setState(() {
                                  page--;
                                  _reload(c);
                                }),
                                child: const Text('Newer messages'),
                              ),
                          ],
                        ),
                      ),
                    if (messages.isEmpty)
                      const EmptyState(
                        title: 'Start the conversation',
                        message:
                            'Coordinate arrival and access here. Contact details and outside payment arrangements are blocked.',
                        icon: Icons.chat_bubble_outline_rounded,
                      ),
                    for (final m in messages) ...[
                      _MessageBubble(
                        message: m,
                        isMine: m['sender_id'] == c.userId,
                        onReport: m['sender_id'] == c.userId
                            ? null
                            : () => openPage<void>(
                                  context,
                                  CommandForm(
                                    title: 'Report an issue',
                                    action: 'report',
                                    extra: {
                                      'entity_type': 'message',
                                      'entity_id': '${m['id']}',
                                    },
                                    fields: const [
                                      FieldSpec('category', 'Issue category'),
                                      FieldSpec(
                                        'explanation',
                                        'Explain what happened',
                                        lines: 5,
                                      ),
                                    ],
                                    button: 'Submit report',
                                    onSaved: (context, result) async {
                                      await Navigator.of(context)
                                          .pushReplacement(
                                        MaterialPageRoute<void>(
                                          builder: (_) => ReportDetail(
                                            id: '${result['id']}',
                                          ),
                                        ),
                                      );
                                    },
                                  ),
                                ),
                      ),
                      const SizedBox(height: 12),
                    ],
                  ],
                ),
              ),
              if (_sendError != null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                  child: Info(_sendError!, warning: true),
                ),
              // Bottom pill composer matching Screen 8 of reference design
              Container(
                decoration: BoxDecoration(
                  color: isDark ? PncPalette.darkSurface : Colors.white,
                  border: Border(
                    top: BorderSide(color: accent.hairline, width: 0.75),
                  ),
                ),
                child: SafeArea(
                  top: false,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Padding(
                          padding: const EdgeInsets.only(bottom: 6),
                          child: Icon(
                            Icons.attach_file_rounded,
                            size: 21,
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Container(
                            decoration: BoxDecoration(
                              color: isDark
                                  ? PncPalette.darkFill
                                  : const Color(0xFFF3F5F4),
                              borderRadius: BorderRadius.circular(24),
                            ),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 2,
                            ),
                            child: TextField(
                              key: const ValueKey('chat-message-input'),
                              controller: input,
                              maxLines: 4,
                              minLines: 1,
                              maxLength: 4000,
                              textInputAction: TextInputAction.send,
                              onSubmitted: (_) => _send(c),
                              decoration: InputDecoration(
                                filled: false,
                                counterText: '',
                                hintText: l10n.messageHint,
                                contentPadding: const EdgeInsets.symmetric(
                                  vertical: 10,
                                ),
                                border: InputBorder.none,
                                enabledBorder: InputBorder.none,
                                focusedBorder: InputBorder.none,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Material(
                          color: colors.primary,
                          shape: const CircleBorder(),
                          child: InkWell(
                            key: const ValueKey('chat-send-button'),
                            customBorder: const CircleBorder(),
                            onTap: _sending ? null : () => _send(c),
                            child: SizedBox(
                              width: 40,
                              height: 40,
                              child: Center(
                                child: _sending
                                    ? CupertinoActivityIndicator(
                                        color: colors.onPrimary,
                                        radius: 8,
                                      )
                                    : Icon(
                                        Icons.send_rounded,
                                        size: 18,
                                        color: colors.onPrimary,
                                      ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _MessageBubble extends StatelessWidget {
  final Json message;
  final bool isMine;
  final VoidCallback? onReport;

  const _MessageBubble({
    required this.message,
    required this.isMine,
    this.onReport,
  });

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final colors = t.colorScheme;
    final isDark = t.brightness == Brightness.dark;
    final incomingBg = isDark
        ? PncPalette.darkFill
        : const Color(0xFFECEFEE);
    final outgoingBg = isDark ? PncPalette.darkDeepTeal : colors.primary;
    final outgoingFg = isDark ? PncPalette.darkInk : colors.onPrimary;
    final bubbleRadius = BorderRadius.only(
      topLeft: const Radius.circular(18),
      topRight: const Radius.circular(18),
      bottomLeft: Radius.circular(isMine ? 18 : 6),
      bottomRight: Radius.circular(isMine ? 6 : 18),
    );

    return Column(
      crossAxisAlignment:
          isMine ? CrossAxisAlignment.end : CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment:
              isMine ? MainAxisAlignment.end : MainAxisAlignment.start,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            if (!isMine) ...[
              Container(
                width: 28,
                height: 28,
                margin: const EdgeInsets.only(right: 8, bottom: 2),
                decoration: BoxDecoration(
                  color: colors.primaryContainer,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.person_rounded,
                  size: 16,
                  color: colors.primary,
                ),
              ),
            ],
            Flexible(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 278),
                child: Container(
                  padding: const EdgeInsets.fromLTRB(14, 10, 14, 8),
                  decoration: BoxDecoration(
                    color: isMine ? outgoingBg : incomingBg,
                    borderRadius: bubbleRadius,
                    border: isDark
                        ? Border.all(
                            color: isMine
                                ? colors.primary.withValues(alpha: 0.35)
                                : PncPalette.darkHairline,
                          )
                        : null,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (!isMine) ...[
                        Text(
                          'Provider',
                          style: t.textTheme.labelSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                            color: colors.primary,
                          ),
                        ),
                        const SizedBox(height: 3),
                      ],
                      SelectableText(
                        '${message['body']}',
                        style: t.textTheme.bodyMedium?.copyWith(
                          color: isMine ? outgoingFg : colors.onSurface,
                          height: 1.38,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Align(
                        alignment: Alignment.centerRight,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              bookingClock(message['created_at']),
                              style: t.textTheme.labelSmall?.copyWith(
                                fontSize: 10.5,
                                color: isMine
                                    ? outgoingFg.withValues(alpha: 0.72)
                                    : colors.onSurfaceVariant,
                              ),
                            ),
                            if (isMine) ...[
                              const SizedBox(width: 4),
                              Icon(
                                Icons.done_all_rounded,
                                size: 13,
                                color: PncAccentTheme.of(context).lime,
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            if (onReport != null)
              IconButton(
                tooltip: 'Report an issue',
                onPressed: onReport,
                visualDensity: VisualDensity.compact,
                icon: Icon(
                  Icons.flag_outlined,
                  size: 16,
                  color: colors.onSurfaceVariant.withValues(alpha: 0.7),
                ),
              ),
          ],
        ),
      ],
    );
  }
}

class NotificationsPage extends StatelessWidget {
  const NotificationsPage({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Notifications')),
    body: PagedRecords(
      action: 'notifications',
      emptyTitle: 'You’re all caught up',
      empty:
          'Booking updates, review decisions and payment events will appear here.',
      emptyIcon: Icons.notifications_none_rounded,
      tile: (context, n) => Card(
        child: ListTile(
          leading: Icon(
            n['read_at'] == null
                ? Icons.notifications_active_rounded
                : Icons.notifications_none_rounded,
          ),
          title: Text('${n['title']}'),
          subtitle: Text('${n['body']}\n${dateTimeText(n['created_at'])}'),
          onTap: () async {
            await runCommand(context, 'mark_notification', {'id': n['id']});
            if (context.mounted && n['entity_id'] != null) {
              await openNotice(
                context,
                '${n['entity_type']}',
                '${n['entity_id']}',
              );
            }
          },
        ),
      ),
    ),
  );
}

Future<void> openNotice(BuildContext context, String type, String id) async {
  final c = AppScope.of(context);
  final Widget target;
  switch (type) {
    case 'booking':
      target = BookingPage(id: id);
    case 'conversation':
      target = ChatPage(id: id);
    case 'restriction':
      target = const RestrictionsPage();
    case 'case':
      target = ReportDetail(id: id);
    case 'provider':
      target = const ProviderApplicationPage();
    case 'listing':
      target = ProviderListingPage(listing: {'id': id});
    case 'payment':
      target = c.administrator
          ? AdminDetail(kind: 'payments', record: {'id': id})
          : PaymentNoticePage(id: id);
    default:
      c.tell(
        'This notification has no available record. Refresh your inbox to see its current status.',
      );
      return;
  }
  await openPage<void>(context, target);
}
