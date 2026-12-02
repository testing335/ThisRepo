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
import 'navigation.dart';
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
        'A private in-app chat opens automatically once a booking is confirmed and protects contact details under FR-50.',
    tile: (context, t) => Card(
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: PncPalette.emeraldSoftDark,
          child: Text(
            userInitials('${t['other_name']}'),
            style: const TextStyle(
              color: PncPalette.emeraldBright,
              fontWeight: FontWeight.w800,
              fontSize: 13,
            ),
          ),
        ),
        title: Text(
          '${t['other_name']}',
          style: Theme.of(context).textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.w800,
          ),
        ),
        subtitle: Text(
          '${object(t['last_message'])['body'] ?? 'Tap to open booking chat'}',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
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

/// Consumer PDF Page 7 & Provider PDF Page 7 — Confirmed -> Chat:
/// - Header: Back button, Peer name + Confirmed green pill, subtitle + #PNC-XXXX, Report flag
/// - Green booking bar: resource + time + Rs XXX + Directions button (Consumer) or Reserved ✓ (Provider)
/// - Outgoing bright emerald bubbles with dark ink & Delivered ✓✓
/// - Amber Privacy guard (FR-50) banner
/// - Arrival Check-in action bar above rounded composer + square green send button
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
  bool _loadingOlder = false;
  bool _hasMoreOlder = true;
  final List<Json> _olderMessages = [];
  String? _sendError;
  String? _pendingSendId;
  String? _pendingSendBody;
  Future<dynamic>? _messagesFuture;
  Future<dynamic>? _bookingFuture;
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
      'offset': 0,
    });
    if (widget.bookingId != null && widget.bookingId!.isNotEmpty) {
      _bookingFuture = c.api.read('booking', {'id': widget.bookingId});
    }
  }

  Future<void> _loadOlder(AppController c) async {
    if (_loadingOlder || !_hasMoreOlder) return;
    setState(() => _loadingOlder = true);
    try {
      final nextPage = page + 1;
      final fetched = records(
        await c.api.read('messages', {
          'id': widget.id,
          'limit': 50,
          'offset': nextPage * 50,
        }),
      );
      if (!mounted) return;
      setState(() {
        page = nextPage;
        _hasMoreOlder = fetched.length == 50;
        final existingIds = _olderMessages.map((m) => '${m['id']}').toSet();
        final prepended = fetched
            .where((m) => !existingIds.contains('${m['id']}'))
            .toList();
        _olderMessages.insertAll(0, prepended);
      });
    } catch (e) {
      if (mounted) c.tell(friendlyError(e));
    } finally {
      if (mounted) setState(() => _loadingOlder = false);
    }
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
    // Preserve one idempotency requestId per pending message body across retries (#38).
    if (_pendingSendBody != body || _pendingSendId == null) {
      _pendingSendBody = body;
      _pendingSendId = newId();
    }
    setState(() {
      _sending = true;
      _sendError = null;
    });
    try {
      await c.api.command(
        'send_message',
        {'conversation_id': widget.id, 'body': body},
        requestId: _pendingSendId,
      );
      _pendingSendId = null;
      _pendingSendBody = null;
      input.clear();
      if (mounted) {
        setState(() {
          page = 0;
          _olderMessages.clear();
          _hasMoreOlder = true;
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
    final dark = t.brightness == Brightness.dark;

    return Scaffold(
      body: SafeArea(
        child: FutureBuilder<dynamic>(
          future: _bookingFuture,
          builder: (context, bookingState) {
            final booking = object(bookingState.data);
            final snap = object(booking['snapshot']);
            final listing = object(snap['listing']);
            final vehicle = object(snap['vehicle']);
            final isProvider = booking['provider_id'] == c.userId;
            final status = '${booking['status'] ?? 'confirmed'}';
            final peer = widget.peerName?.isNotEmpty == true
                ? shortDisplayName(widget.peerName)
                : isProvider
                    ? shortDisplayName('${booking['consumer_name'] ?? 'Consumer'}')
                    : shortDisplayName('${booking['provider_name'] ?? 'Provider'}');

            return Column(
              children: [
                // Top Header (Consumer & Provider PDF Page 7)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
                  child: Row(
                    children: [
                      const PncBackButton(),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Flexible(
                                  child: Text(
                                    peer,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: t.textTheme.titleMedium?.copyWith(
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                PncBadgePill(stateText(status)),
                              ],
                            ),
                            Text(
                              isProvider
                                  ? '${vehicle['label'] ?? 'Vehicle'} · ${bookingCode(widget.bookingId)}'
                                  : '${listing['title'] ?? 'Approved Hub'} · Provider · ${bookingCode(widget.bookingId)}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: t.textTheme.bodySmall,
                            ),
                          ],
                        ),
                      ),
                      Material(
                        color: colors.surface,
                        shape: CircleBorder(
                          side: BorderSide(color: accent.hairline),
                        ),
                        child: IconButton(
                          tooltip: 'Report conversation',
                          icon: Icon(
                            Icons.flag_outlined,
                            size: 19,
                            color: colors.onSurfaceVariant,
                          ),
                          onPressed: () => openPage<void>(
                            context,
                            CommandForm(
                              title: 'Report conversation',
                              action: 'report',
                              extra: {
                                'entity_type': 'conversation',
                                'entity_id': widget.id,
                              },
                              fields: const [
                                FieldSpec('category', 'Issue category'),
                                FieldSpec(
                                  'explanation',
                                  'Describe the chat issue',
                                  lines: 4,
                                ),
                              ],
                              button: 'Submit report',
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

                // Green Booking Summary Bar
                if (booking.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 12,
                      ),
                      decoration: BoxDecoration(
                        color: dark
                            ? PncPalette.emeraldSoftDark
                            : PncPalette.emeraldSoftLight,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: dark
                              ? PncPalette.emeraldBorderDark
                              : PncPalette.emeraldBorderLight,
                        ),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '${listing['title'] ?? 'Reserved slot'} · ${label(listing['service_type'])}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: t.textTheme.titleSmall?.copyWith(
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  '${bookingClock(booking['starts_at'])}–${bookingClock(booking['ends_at'])} PKT · ${pkrShort(booking['amount_minor'])} post-service',
                                  style: t.textTheme.bodySmall,
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 10),
                          if (!isProvider && widget.bookingId != null)
                            FilledButton(
                              onPressed: () => openPage<void>(
                                context,
                                DirectionsPage(bookingId: widget.bookingId!),
                              ),
                              style: FilledButton.styleFrom(
                                minimumSize: const Size(0, 38),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 8,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                              ),
                              child: const Text('Directions'),
                            )
                          else
                            Text(
                              'Reserved ✓',
                              style: t.textTheme.labelMedium?.copyWith(
                                color: dark
                                    ? PncPalette.emeraldBright
                                    : PncPalette.emeraldDeep,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),

                // Messages List
                Expanded(
                  child: FutureBuilder<dynamic>(
                    future: _messagesFuture,
                    builder: (context, state) {
                      final closed = _closedByServer ||
                          (state.hasError && _isClosedError(state.error!));
                      if (closed) {
                        return PageBody(
                          children: [
                            EmptyState(
                              title: l10n.chatClosedTitle,
                              message: l10n.chatClosedBody,
                              icon: Icons.lock_outline_rounded,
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

                      final newest = records(state.data);
                      final newestIds = newest.map((m) => '${m['id']}').toSet();
                      final messages = <Json>[
                        ..._olderMessages.where(
                          (m) => !newestIds.contains('${m['id']}'),
                        ),
                        ...newest,
                      ];
                      final canLoadOlder =
                          _hasMoreOlder && (newest.length == 50 || page > 0);
                      return ListView(
                        padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                        children: [
                          if (canLoadOlder)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 10),
                              child: Center(
                                child: OutlinedButton.icon(
                                  key: const ValueKey('chat-load-older-btn'),
                                  onPressed: _loadingOlder
                                      ? null
                                      : () => _loadOlder(c),
                                  icon: _loadingOlder
                                      ? const SizedBox(
                                          width: 14,
                                          height: 14,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2,
                                          ),
                                        )
                                      : const Icon(Icons.history_rounded, size: 17),
                                  label: Text(
                                    _loadingOlder
                                        ? 'Loading older messages…'
                                        : 'Load older messages',
                                  ),
                                ),
                              ),
                            ),
                          if (booking.isNotEmpty)
                            Center(
                              child: Container(
                                margin: const EdgeInsets.only(bottom: 14),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 5,
                                ),
                                decoration: BoxDecoration(
                                  color: accent.groupedSurface,
                                  borderRadius: BorderRadius.circular(99),
                                ),
                                child: Text(
                                  isProvider
                                      ? 'You approved ${bookingCode(widget.bookingId)}'
                                      : 'Booking ${bookingCode(widget.bookingId)} accepted by provider',
                                  style: t.textTheme.labelSmall,
                                ),
                              ),
                            ),
                          if (messages.isEmpty)
                            const EmptyState(
                              title: 'Start coordinating arrival',
                              message:
                                  'Share gate instructions or arrival ETA. Contact details and off-platform payments are automatically blocked.',
                              icon: Icons.chat_bubble_outline_rounded,
                            ),
                          for (final m in messages) ...[
                            _MessageBubble(
                              message: m,
                              isMine: m['sender_id'] == c.userId,
                              peerName: peer,
                            ),
                            const SizedBox(height: 12),
                          ],
                          // Privacy guard (FR-50) amber banner
                          Container(
                            margin: const EdgeInsets.only(top: 6),
                            padding: const EdgeInsets.all(13),
                            decoration: BoxDecoration(
                              color: dark
                                  ? PncPalette.darkAmberSoft
                                  : PncPalette.amberSoft,
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: dark
                                    ? PncPalette.darkAmberBorder
                                    : PncPalette.amberInk.withValues(alpha: 0.3),
                              ),
                            ),
                            child: Text.rich(
                              TextSpan(
                                style: t.textTheme.bodySmall?.copyWith(
                                  color: dark
                                      ? PncPalette.darkAmberInk
                                      : PncPalette.amberInk,
                                  height: 1.4,
                                ),
                                children: [
                                  const TextSpan(
                                    text: 'Privacy guard (FR-50): ',
                                    style:
                                        TextStyle(fontWeight: FontWeight.w800),
                                  ),
                                  TextSpan(
                                    text:
                                        'Phone numbers, emails, URLs, and social handles are automatically blocked in chat. Scheduling dates and times are permitted.',
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                ),

                if (_sendError != null)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                    child: Info(_sendError!, warning: true),
                  ),

                // Role-aligned quick action bar (#23):
                // Consumer checks in on confirmed; Provider starts service ONLY after check-in.
                if (widget.bookingId != null &&
                    ((!isProvider && status == 'confirmed') ||
                        (isProvider && status == 'checked_in')))
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 11,
                      ),
                      decoration: BoxDecoration(
                        color: dark
                            ? PncPalette.emeraldSoftDark
                            : PncPalette.emeraldSoftLight,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: dark
                              ? PncPalette.emeraldBorderDark
                              : PncPalette.emeraldBorderLight,
                        ),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              isProvider
                                  ? 'Consumer checked in — ready to start?'
                                  : 'Arrived at ${listing['title'] ?? 'hub'}?',
                              style: t.textTheme.bodySmall?.copyWith(
                                fontWeight: FontWeight.w700,
                                color: colors.onSurface,
                              ),
                            ),
                          ),
                          GestureDetector(
                            onTap: () async {
                              try {
                                final cmd =
                                    isProvider ? 'start_service' : 'check_in';
                                await c.api.command(cmd, {
                                  'id': widget.bookingId,
                                });
                                await c.refresh();
                                if (context.mounted) {
                                  await openPage<void>(
                                    context,
                                    BookingPage(id: widget.bookingId!),
                                  );
                                }
                              } catch (e) {
                                c.tell(friendlyError(e));
                              }
                            },
                            child: Text(
                              isProvider
                                  ? 'Start service →'
                                  : 'Check in & start →',
                              style: t.textTheme.labelMedium?.copyWith(
                                color: dark
                                    ? PncPalette.emeraldBright
                                    : PncPalette.emeraldDeep,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),

                // Bottom Composer
                Container(
                  padding: const EdgeInsets.fromLTRB(14, 8, 14, 10),
                  decoration: BoxDecoration(
                    color: colors.surface,
                    border: Border(
                      top: BorderSide(color: accent.hairline, width: 0.8),
                    ),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Expanded(
                        child: TextField(
                          key: const ValueKey('chat-message-input'),
                          controller: input,
                          maxLines: 4,
                          minLines: 1,
                          maxLength: 4000,
                          textInputAction: TextInputAction.send,
                          onSubmitted: (_) => _send(c),
                          decoration: InputDecoration(
                            counterText: '',
                            hintText: isProvider
                                ? 'Message consumer...'
                                : 'Message provider...',
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 11,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Material(
                        color: PncPalette.emerald,
                        borderRadius: BorderRadius.circular(14),
                        child: InkWell(
                          key: const ValueKey('chat-send-button'),
                          borderRadius: BorderRadius.circular(14),
                          onTap: _sending ? null : () => _send(c),
                          child: SizedBox(
                            width: 46,
                            height: 46,
                            child: Center(
                              child: _sending
                                  ? const CupertinoActivityIndicator(
                                      color: PncPalette.emeraldOnBright,
                                      radius: 8,
                                    )
                                  : const Icon(
                                      Icons.send_rounded,
                                      size: 20,
                                      color: PncPalette.emeraldOnBright,
                                    ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _MessageBubble extends StatelessWidget {
  final Json message;
  final bool isMine;
  final String peerName;

  const _MessageBubble({
    required this.message,
    required this.isMine,
    required this.peerName,
  });

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final colors = t.colorScheme;
    final dark = t.brightness == Brightness.dark;
    final incomingBg =
        dark ? PncPalette.darkSurfaceElevated : colors.surface;
    final outgoingBg = PncPalette.emerald;
    final outgoingFg = PncPalette.emeraldOnBright;

    return Align(
      alignment: isMine ? Alignment.centerRight : Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 292),
        child: Container(
          padding: const EdgeInsets.fromLTRB(14, 11, 14, 9),
          decoration: BoxDecoration(
            color: isMine ? outgoingBg : incomingBg,
            borderRadius: BorderRadius.only(
              topLeft: const Radius.circular(16),
              topRight: const Radius.circular(16),
              bottomLeft: Radius.circular(isMine ? 16 : 4),
              bottomRight: Radius.circular(isMine ? 4 : 16),
            ),
            border: isMine
                ? null
                : Border.all(color: PncAccentTheme.of(context).hairline),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SelectableText(
                '${message['body']}',
                style: t.textTheme.bodyMedium?.copyWith(
                  color: isMine ? outgoingFg : colors.onSurface,
                  fontWeight: isMine ? FontWeight.w500 : FontWeight.w400,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 6),
              Row(
                mainAxisAlignment:
                    isMine ? MainAxisAlignment.end : MainAxisAlignment.spaceBetween,
                children: [
                  Flexible(
                    child: Text(
                      isMine
                          ? '${bookingClock(message['created_at'])} · Sent ✓'
                          : '$peerName · ${bookingClock(message['created_at'])}',
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w600,
                        color: isMine
                            ? outgoingFg.withValues(alpha: 0.78)
                            : colors.onSurfaceVariant,
                      ),
                    ),
                  ),
                  if (!isMine && message['id'] != null && message['hidden'] != true)
                    Semantics(
                      button: true,
                      label: 'Report message',
                      child: InkWell(
                        key: ValueKey('report-message-${message['id']}'),
                        borderRadius: BorderRadius.circular(8),
                        onTap: () => openPage<void>(
                          context,
                          CommandForm(
                            title: 'Report message',
                            action: 'report',
                            extra: {
                              'entity_type': 'message',
                              'entity_id': '${message['id']}',
                            },
                            fields: const [
                              FieldSpec('category', 'Issue category'),
                              FieldSpec(
                                'explanation',
                                'Describe why this message violates policy',
                                lines: 4,
                              ),
                            ],
                            button: 'Submit report',
                          ),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.flag_outlined,
                                size: 13,
                                color: colors.onSurfaceVariant,
                              ),
                              const SizedBox(width: 3),
                              Text(
                                'Report',
                                style: TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w700,
                                  color: colors.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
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
          'Booking updates, verification decisions, reminders, and payment receipts appear here (FR-54).',
      emptyIcon: Icons.notifications_none_rounded,
      tile: (context, n) => Card(
        child: ListTile(
          leading: CircleAvatar(
            backgroundColor: n['read_at'] == null
                ? PncPalette.emeraldSoftDark
                : PncAccentTheme.of(context).groupedSurface,
            child: Icon(
              n['read_at'] == null
                  ? Icons.notifications_active_rounded
                  : Icons.notifications_none_rounded,
              color: n['read_at'] == null
                  ? PncPalette.emeraldBright
                  : Theme.of(context).colorScheme.onSurfaceVariant,
              size: 19,
            ),
          ),
          title: Text(
            '${n['title']}',
            style: Theme.of(context).textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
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
