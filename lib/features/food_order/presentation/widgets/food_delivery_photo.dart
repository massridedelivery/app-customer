import 'package:customer_app/core/constants/app_colors.dart';
import 'package:customer_app/core/constants/app_typography.dart';
import 'package:customer_app/core/utils/app_dates.dart';
import 'package:customer_app/features/food_order/data/repositories/food_order_repository_impl.dart';
import 'package:customer_app/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// The rider's photo of the handover: small, and full screen on a tap.
/// Nothing when the order has none.
///
/// The photo is behind a link that lasts five minutes, so one is asked for on
/// every open and neither it nor the photo is kept on the phone.
class FoodDeliveryPhoto extends ConsumerStatefulWidget {
  const FoodDeliveryPhoto({
    super.key,
    required this.proofKey,
    this.deliveredAt,
    this.address,
    this.riderName,
    this.margin = EdgeInsets.zero,
  });

  final String? proofKey;
  final String? deliveredAt;
  final String? address;
  final String? riderName;
  final EdgeInsets margin;

  @override
  ConsumerState<FoodDeliveryPhoto> createState() => _FoodDeliveryPhotoState();
}

class _FoodDeliveryPhotoState extends ConsumerState<FoodDeliveryPhoto> {
  String? _url;
  bool _failed = false;
  bool _opening = false;

  bool get _has => (widget.proofKey ?? '').isNotEmpty;

  @override
  void initState() {
    super.initState();
    if (_has) _load();
  }

  @override
  void didUpdateWidget(FoodDeliveryPhoto old) {
    super.didUpdateWidget(old);
    if (old.proofKey != widget.proofKey) {
      _url = null;
      if (_has) _load();
    }
  }

  Future<String?> _load() async {
    final key = widget.proofKey!;
    String? url;
    try {
      url = await ref.read(foodOrderRepositoryProvider).getMediaViewUrl(key);
    } catch (e) {
      debugPrint('Delivery photo link failed: $e');
    }
    if (!mounted || key != widget.proofKey) return null;
    setState(() {
      _url = url ?? _url;
      _failed = url == null;
    });
    return url;
  }

  Future<void> _open() async {
    if (_opening) return;
    _opening = true;
    final retrying = _failed;
    final url = await _load();
    _opening = false;
    // A tap on "try again" brings the small one back first.
    if (url == null || retrying || !mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        fullscreenDialog: true,
        builder: (_) => _FoodDeliveryPhotoViewer(
          url: url,
          deliveredAt: widget.deliveredAt,
          address: widget.address,
          riderName: widget.riderName,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!_has) return const SizedBox.shrink();
    final l10n = AppLocalizations.of(context)!;
    final url = _url;
    final at = DateTime.tryParse(widget.deliveredAt ?? '')?.toLocal();
    return Padding(
      padding: widget.margin,
      child: Material(
        color: AppColors.foundationGrayscale100,
        borderRadius: BorderRadius.circular(12),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          key: const Key('foodDeliveryPhoto'),
          onTap: _open,
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: Row(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: SizedBox.square(
                    dimension: 64,
                    child: url == null || _failed
                        ? const _NoPhoto()
                        : Image.network(
                            url,
                            fit: BoxFit.cover,
                            cacheWidth:
                                (64 *
                                        MediaQuery.devicePixelRatioOf(context) *
                                        2)
                                    .round(),
                            errorBuilder: (_, _, _) {
                              WidgetsBinding.instance.addPostFrameCallback((_) {
                                if (mounted && !_failed && url == _url) {
                                  setState(() => _failed = true);
                                }
                              });
                              return const _NoPhoto();
                            },
                          ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(l10n.foodPhotoTitle, style: AppTypography.label2),
                      const SizedBox(height: 2),
                      Text(
                        _failed
                            ? l10n.foodPhotoRetry
                            : [
                                if (at != null) AppDates.of(context).clock(at),
                                l10n.foodPhotoOpen,
                              ].join(' • '),
                        style: AppTypography.caption5.copyWith(
                          color: AppColors.semanticGrayNeutralFgMidOnWhite,
                        ),
                      ),
                    ],
                  ),
                ),
                Icon(
                  _failed ? Icons.refresh : Icons.chevron_right,
                  color: AppColors.foundationGrayscale600,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _NoPhoto extends StatelessWidget {
  const _NoPhoto();

  @override
  Widget build(BuildContext context) => const ColoredBox(
    color: AppColors.foundationGrayscale200,
    child: Icon(
      Icons.photo_camera_outlined,
      color: AppColors.foundationGrayscale600,
    ),
  );
}

/// Full screen: pinch to zoom, close to go back.
class _FoodDeliveryPhotoViewer extends StatelessWidget {
  const _FoodDeliveryPhotoViewer({
    required this.url,
    this.deliveredAt,
    this.address,
    this.riderName,
  });

  final String url;
  final String? deliveredAt;
  final String? address;
  final String? riderName;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final at = DateTime.tryParse(deliveredAt ?? '')?.toLocal();
    final lines = [
      if ((address ?? '').isNotEmpty) address!,
      if ((riderName ?? '').isNotEmpty) l10n.foodPhotoBy(riderName!),
    ];
    return Scaffold(
      key: const Key('foodDeliveryPhotoViewer'),
      backgroundColor: AppColors.foundationGrayscale1400,
      appBar: AppBar(
        backgroundColor: AppColors.foundationGrayscale1400,
        foregroundColor: Colors.white,
        elevation: 0,
        leading: const CloseButton(),
        title: Text(
          l10n.foodPhotoTitle,
          style: AppTypography.heading5.copyWith(color: Colors.white),
        ),
      ),
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: InteractiveViewer(
                maxScale: 5,
                child: Center(
                  child: Image.network(
                    url,
                    fit: BoxFit.contain,
                    loadingBuilder: (_, child, progress) => progress == null
                        ? child
                        : const CircularProgressIndicator(color: Colors.white),
                    errorBuilder: (_, _, _) => const Icon(
                      Icons.broken_image_outlined,
                      size: 48,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (at != null)
                    Text(
                      l10n.foodPhotoDeliveredAt(AppDates.of(context).time(at)),
                      style: AppTypography.heading4.copyWith(
                        color: Colors.white,
                      ),
                    ),
                  for (final line in lines)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text(
                        line,
                        style: AppTypography.caption4.copyWith(
                          color: AppColors.foundationGrayscale300,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
