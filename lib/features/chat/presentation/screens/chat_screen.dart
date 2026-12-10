import 'package:customer_app/features/advance_booking/domain/contact_window.dart';
import 'package:customer_app/features/advance_booking/presentation/advance_common.dart';
import 'package:customer_app/features/advance_booking/presentation/advance_driver_card.dart';
import 'package:customer_app/features/advance_booking/presentation/scheduled_ride_screen.dart';
import 'package:customer_app/features/call/domain/call_models.dart';
import 'package:customer_app/features/call/presentation/order_call_button.dart';
import 'package:customer_app/core/constants/app_colors.dart';
import 'package:customer_app/core/constants/app_typography.dart';
import 'package:customer_app/core/utils/back_or_go.dart';
import 'package:customer_app/core/widgets/mass_loading_m.dart';
import 'package:customer_app/core/utils/plate_format.dart';
import 'package:customer_app/features/chat/domain/chat_peer.dart';
import 'package:customer_app/features/chat/domain/models/chat_message.dart';
import 'package:customer_app/features/chat/presentation/controllers/chat_controller.dart';
import 'package:customer_app/features/chat/presentation/widgets/chat_image_widgets.dart';
import 'package:customer_app/features/chat/presentation/widgets/chat_system_note.dart';
import 'package:customer_app/features/live_ride/presentation/controllers/live_ride_controller.dart';
import 'package:customer_app/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class ChatScreen extends ConsumerStatefulWidget {
  final String jobId;

  /// Who the chat is with when it isn't the live ride's (a ride booked
  /// ahead, before it starts).
  final ChatPeer? peer;

  const ChatScreen({super.key, required this.jobId, this.peer});

  @override
  ConsumerState<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends ConsumerState<ChatScreen> {
  final TextEditingController _controller = TextEditingController();
  final ScrollController _scrollController = ScrollController();

  @override
  void initState() {
    super.initState();
    // Scroll to bottom after frame rendering
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => _scrollToBottom(animated: false),
    );
    _scrollController.addListener(() {
      if (_scrollController.position.pixels <= 100) {
        ref
            .read(chatControllerProvider((id: widget.jobId, kind: ChatKind.ride)).notifier)
            .fetchMoreMessages();
      }
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _scrollToBottom({bool animated = true}) {
    if (!_scrollController.hasClients) return;
    if (animated) {
      _scrollController.animateTo(
        _scrollController.position.maxScrollExtent,
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOut,
      );
    } else {
      _scrollController.jumpTo(_scrollController.position.maxScrollExtent);
    }
  }

  void _sendMessage() {
    final text = _controller.text.trim();
    if (text.isEmpty) return;

    ref.read(chatControllerProvider((id: widget.jobId, kind: ChatKind.ride)).notifier).sendMessage(text);
    _controller.clear();

    WidgetsBinding.instance.addPostFrameCallback((_) => _scrollToBottom());
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final chatState = ref.watch(chatControllerProvider((id: widget.jobId, kind: ChatKind.ride)));
    // Only the two fields the header needs — a whole-state watch rebuilt the
    // entire chat on every ~2s driver-location socket tick.
    final (rideJobId, rideDriverName, rideVehicleType, ridePlate) = ref.watch(
      liveRideControllerProvider.select(
        (s) => (
          s.jobId,
          s.driverName,
          s.vehicleType,
          formatPlate(s.vehiclePlate, s.vehicleProvince),
        ),
      ),
    );

    final isActiveJob = rideJobId == widget.jobId;
    // Not the live ride: maybe a ride booked ahead whose driver hasn't set
    // off (e.g. a chat push before pickup). Its driver comes from the
    // booking, and back goes to it rather than the live screen.
    final booking = isActiveJob
        ? null
        : ref.watch(
            scheduledRidesProvider.select(
              (r) => r.value
                  ?.where((b) => b.id == widget.jobId && !b.isLive)
                  .firstOrNull,
            ),
          );
    final peer =
        widget.peer ?? (booking == null ? null : bookingChatPeer(booking));
    final backTo = booking == null
        ? '/live/${widget.jobId}'
        : '/scheduled/${widget.jobId}';
    final driverName = isActiveJob
        ? (rideDriverName ?? l10n.liveChatDriver)
        : (peer?.name ?? l10n.liveChatDriver);
    // Header subtitle: car model + plate and province (e.g. "Honda City •
    // กภ1234 กรุงเทพมหานคร"), falling
    // back to a generic label until the driver details arrive.
    final vehicleInfo = isActiveJob
        ? [
            rideVehicleType,
            ridePlate,
          ].where((e) => (e ?? '').trim().isNotEmpty).join('  •  ')
        : (peer?.subtitle ?? '');
    final headerSubtitle = vehicleInfo.isNotEmpty
        ? vehicleInfo
        : l10n.liveChatSubtitle;

    // Automatically scroll to bottom when new messages arrive
    ref.listen(chatControllerProvider((id: widget.jobId, kind: ChatKind.ride)), (previous, next) {
      if (previous != null && previous.messages.length < next.messages.length) {
        WidgetsBinding.instance.addPostFrameCallback((_) => _scrollToBottom());
      }
      // A failed send drops the optimistic bubble; the inline error UI only
      // shows on an empty thread, so surface a snackbar otherwise.
      // A ride booked ahead whose driver can't be messaged yet: say from
      // when, whatever the thread holds.
      if (next.error == ContactNotOpen.code &&
          previous?.error != ContactNotOpen.code) {
        final opensAt = ref.read(contactOpensAtProvider)[widget.jobId];
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(
              content: Text(
                opensAt != null
                    ? contactOpensText(context, opensAt)
                    : l10n.advanceContactNotOpen,
              ),
            ),
          );
        return;
      }
      if (next.error != null &&
          next.error != previous?.error &&
          next.messages.isNotEmpty) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(content: Text(l10n.liveChatSendFailed)),
          );
      }
    });

    final scaffold = Scaffold(
      backgroundColor: AppColors.white,
      appBar: AppBar(
        actions: [
          ChatHeaderCallButton(
            kind: CallKind.ride,
            jobId: widget.jobId,
            status: ref.watch(
              liveRideControllerProvider.select(
                (s) => s.jobId == widget.jobId ? s.jobStatus : null,
              ),
            ),
          ),
        ],
        backgroundColor: AppColors.aberGreen,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: AppColors.white),
          onPressed: () => backOrGo(context, backTo),
        ),
        title: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    driverName,
                    style: AppTypography.heading4.copyWith(
                      color: AppColors.white,
                    ),
                  ),
                  Text(
                    headerSubtitle,
                    key: const Key('chatHeaderSubtitle'),
                    // One line in the app bar: the province, at the end, is
                    // what an ellipsis cuts.
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTypography.caption5.copyWith(
                      color: AppColors.white.withValues(alpha: 0.8),
                    ),
                  ),
                ],
              ),
            ),
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.grey.shade200,
              ),
              child: Icon(Icons.person, color: Colors.grey.shade500, size: 24),
            ),
          ],
        ),
      ),
      body: Column(
        children: [
          // Loading Indicator or Error Alert
          if (chatState.isLoading && chatState.messages.isEmpty)
            const Expanded(child: Center(child: MassLoadingM(size: 72)))
          else if (chatState.error != null && chatState.messages.isEmpty)
            Expanded(
              child: Center(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      l10n.liveChatLoadFailed,
                      style: AppTypography.label2.copyWith(
                        color: AppColors.error,
                      ),
                    ),
                    const SizedBox(height: 8),
                    ElevatedButton(
                      onPressed: () {
                        ref
                            .read(chatControllerProvider((id: widget.jobId, kind: ChatKind.ride)).notifier)
                            .fetchChatHistory();
                      },
                      child: Text(l10n.retry),
                    ),
                  ],
                ),
              ),
            )
          else
            Expanded(
              child: ListView.builder(
                controller: _scrollController,
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 16,
                ),
                itemCount:
                    chatState.messages.length +
                    (chatState.isLoadingMore ? 1 : 0),
                itemBuilder: (context, index) {
                  if (chatState.isLoadingMore && index == 0) {
                    return const Padding(
                      padding: EdgeInsets.symmetric(vertical: 8.0),
                      child: Center(
                        child: SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                      ),
                    );
                  }

                  final actualIndex = chatState.isLoadingMore
                      ? index - 1
                      : index;
                  final message = chatState.messages[actualIndex];
                  final isMe =
                      message.senderId == 'me' ||
                      message.senderRole == 'customer';
                  if (message.isSystem) {
                    return ChatSystemNote(text: message.text);
                  }
                  if (message.isImage) {
                    return ChatRoomImageBubble(
                      room: (id: widget.jobId, kind: ChatKind.ride),
                      message: message,
                      isMe: isMe,
                    );
                  }
                  return _buildMessageBubble(message, isMe: isMe);
                },
              ),
            ),

          // Input Area
          Container(
            padding: EdgeInsets.only(
              left: 16,
              right: 16,
              top: 12,
              bottom: MediaQuery.of(context).padding.bottom + 12, // Safe area
            ),
            decoration: BoxDecoration(
              color: AppColors.white,
              boxShadow: [
                BoxShadow(
                  color: AppColors.black.withValues(alpha: 0.05),
                  blurRadius: 10,
                  offset: const Offset(0, -5),
                ),
              ],
            ),
            child: Row(
              children: [
                ChatAttachButton(
                  onSend: (bytes, caption) {
                    ref
                        .read(chatControllerProvider((id: widget.jobId, kind: ChatKind.ride)).notifier)
                        .sendImage(bytes, caption: caption);
                  },
                ),
                Expanded(
                  child: Container(
                    decoration: BoxDecoration(
                      color: AppColors.grey100,
                      borderRadius: BorderRadius.circular(24),
                    ),
                    child: TextField(
                      controller: _controller,
                      decoration: InputDecoration(
                        hintText: l10n.liveChatHint,
                        hintStyle: AppTypography.caption4.copyWith(
                          color: AppColors.semanticGrayNeutralFgLowOnWhite,
                        ),
                        border: InputBorder.none,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 20,
                          vertical: 14,
                        ),
                      ),
                      onSubmitted: (_) => _sendMessage(),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                InkWell(
                  onTap: _sendMessage,
                  child: const Icon(
                    Icons.send,
                    color: AppColors.aberGreen,
                    size: 28,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
    return BackOrGoScope(fallback: backTo, child: scaffold);
  }

  Widget _buildMessageBubble(ChatMessage message, {required bool isMe}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        mainAxisAlignment: isMe
            ? MainAxisAlignment.end
            : MainAxisAlignment.start,
        children: [
          Container(
            constraints: BoxConstraints(
              maxWidth: MediaQuery.of(context).size.width * 0.75,
            ),
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
            decoration: BoxDecoration(
              color: isMe ? AppColors.aberGreen : AppColors.grey100,
              borderRadius: BorderRadius.only(
                topLeft: const Radius.circular(20),
                topRight: const Radius.circular(20),
                bottomLeft: Radius.circular(isMe ? 20 : 0),
                bottomRight: Radius.circular(isMe ? 0 : 20),
              ),
            ),
            child: Text(
              message.text,
              style: AppTypography.caption4.copyWith(
                color: isMe
                    ? AppColors.white
                    : AppColors.semanticGrayNeutralFgHigh,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
