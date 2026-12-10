/// Who a ride chat is with, for its header, when the chat is opened from a
/// screen other than the live ride (e.g. a ride booked ahead, before it
/// starts): the live ride's own driver details aren't loaded there.
class ChatPeer {
  const ChatPeer({this.name, this.subtitle});

  final String? name;

  /// "Honda Wave สีแดง  •  QA 9999".
  final String? subtitle;
}
