import 'package:fixkaro_app/features/customer_web/presentation/views/customer_web_cash_due_view.dart';
import 'package:fixkaro_app/core/services/feature_flag_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../booking/data/cash_payment_recorder.dart';
import '../../../../core/design_system/fixkaro_design_system.dart';
import '../../../../features/booking/data/booking_repository.dart';
import '../../../../features/booking/data/payment_repository.dart';
import '../../../../features/booking/domain/booking_model.dart';
import '../../../../features/booking/domain/payment_model.dart';
import '../../../customer/presentation/customer_invoice_view.dart';
import '../widgets/customer_web_responsive_container.dart';
import '../widgets/dimensional_3d_card.dart';
import '../../../../core/services/localization_service.dart';

class CustomerWebPaymentView extends StatefulWidget {
  final BookingModel booking;
  final VoidCallback? onPaymentSuccess;
  final VoidCallback? onBack;

  const CustomerWebPaymentView({
    super.key,
    required this.booking,
    this.onPaymentSuccess,
    this.onBack,
  });

  @override
  State<CustomerWebPaymentView> createState() => _CustomerWebPaymentViewState();
}

class _CustomerWebPaymentViewState extends State<CustomerWebPaymentView> {
  final PaymentRepository _paymentRepository = PaymentRepository.instance;

  // idle | processing | verifying | success | failure
  String _phase = 'idle';
  late bool _isPaid;
  String? _transactionId;
  String? _errorMessage;
  int _selectedMethodIndex = 0; // Both open Razorpay, which shows the QR itself

  bool get _isProcessing => _phase == 'processing' || _phase == 'verifying';

  String get _phaseLabel {
    switch (_phase) {
      case 'processing':
        return tr('web.payment.connecting_to_payment_gateway');
      case 'verifying':
        return tr('web.payment.verifying_with_server');
      default:
        return tr('web.payment.pay_now');
    }
  }

  @override
  void initState() {
    super.initState();
    _isPaid = widget.booking.isPaymentSettled;
    if (_isPaid) _phase = 'success';
  }

  @override
  void didUpdateWidget(CustomerWebPaymentView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.booking.id != widget.booking.id ||
        oldWidget.booking.paymentStatus != widget.booking.paymentStatus) {
      setState(() {
        _isPaid = widget.booking.isPaymentSettled;
        if (_isPaid) {
          _phase = 'success';
        } else if (_phase == 'success') {
          _phase = 'idle';
          _transactionId = null;
          _errorMessage = null;
        }
      });
    }
  }

  Future<void> _handlePay() async {
    // The flag can be switched off while this page is open
    if (!FeatureFlagService.instance.offerOnlinePayment) {
      setState(() {});
      return;
    }
    if (_isProcessing) return;

    setState(() {
      _phase = 'processing';
      _errorMessage = null;
    });

    try {
      final payableAmount = widget.booking.amountDue ?? widget.booking.totalPrice;

      final result = await _paymentRepository.processPayment(
        bookingId: widget.booking.id,
        method: PaymentMethodType.upi,
        amount: payableAmount,
      );

      if (!mounted) return;

      if (result.isSuccess) {
        BookingRepository.instance.updatePaymentStatus(
          widget.booking.id,
          paymentStatus: 'Paid Online',
          paymentMethod: 'UPI',
        );
        setState(() {
          _phase = 'success';
          _isPaid = true;
          _transactionId = result.transaction.transactionId;
        });
        widget.onPaymentSuccess?.call();
      } else {
        setState(() {
          _phase = 'failure';
          _errorMessage = result.message ??
              tr('web.payment.payment_verification_was_declined_please');
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _phase = 'failure';
        _errorMessage = tr('web.payment.payment_gateway_encountered_a_network');
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final isMobile = CustomerWebResponsiveContainer.isMobile(context);
    // "I paid in cash" was sent: show where it stands, and no way to pay a second time
    final cashClaimed = !_isPaid && CashPaymentRecorder.blocksOnlinePayment(widget.booking.id);

    // Online payments are off: say how to pay instead of offering a gateway. A claim already sent is shown
    // below instead, so the same cash is never asked for twice
    if (!FeatureFlagService.instance.offerOnlinePayment && !_isPaid && !cashClaimed) {
      return CustomerWebCashDueView(booking: widget.booking, onBack: widget.onBack ?? () => Navigator.of(context).maybePop());
    }

    return CustomerWebResponsiveContainer(
      padding: EdgeInsets.symmetric(
        vertical: isMobile ? 16 : 32,
        horizontal: isMobile ? 12 : 20,
      ),
      child: Center(
        child: SingleChildScrollView(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: Dimensional3DCard(
              elevation: 3,
              backgroundColor: Colors.white,
              borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusXl),
              padding: EdgeInsets.all(isMobile ? 16 : 28),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // ── Top Header ──────────────────────────────────────
                  Row(
                    children: [
                      if (widget.onBack != null) ...[
                        InkWell(
                          onTap: _isProcessing ? null : widget.onBack,
                          borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusSm),
                          child: Container(
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: FixKaroDesignSystem.heroSurface,
                              borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusSm),
                              border: Border.all(color: FixKaroDesignSystem.cardBorder),
                            ),
                            child: const Icon(
                              Icons.arrow_back_rounded,
                              size: 18,
                              color: FixKaroDesignSystem.brandNavy,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                      ],
                      Expanded(
                        child: Text(
                          _isPaid ? tr('web.payment.payment_receipt') : tr('web.payment.invoice_checkout'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: isMobile ? 18 : 20,
                            fontWeight: FontWeight.w900,
                            color: FixKaroDesignSystem.brandNavy,
                            letterSpacing: -0.4,
                          ),
                        ),
                      ),
                      if (_isPaid) ...[
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(
                            color: FixKaroDesignSystem.successGreen.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusPill),
                            border: Border.all(
                              color: FixKaroDesignSystem.successGreen.withValues(alpha: 0.35),
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.check_circle_rounded, size: 12, color: FixKaroDesignSystem.successGreen),
                              SizedBox(width: 4),
                              Text(
                                tr('web.payment.paid'),
                                style: TextStyle(
                                  color: FixKaroDesignSystem.successGreen,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 11,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 20),

                  // ── Booking Summary Box ─────────────────────────────
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: FixKaroDesignSystem.ivoryMist,
                      borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusMd),
                      border: Border.all(color: FixKaroDesignSystem.cardBorder),
                      boxShadow: FixKaroDesignSystem.dimensionalShadow(elevation: 1),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _buildRow(tr('booking_id'), widget.booking.displayReference, isCopyable: true),
                        const Divider(color: FixKaroDesignSystem.cardBorder, height: 16),
                        _buildRow(tr('web.payment.service'), widget.booking.service.name, icon: Icons.build_circle_outlined),
                        const SizedBox(height: 6),
                        _buildRow(tr('web.payment.address'), widget.booking.address.fullAddress, icon: Icons.location_on_outlined),
                        if (_transactionId != null) ...[
                          const Divider(color: FixKaroDesignSystem.cardBorder, height: 16),
                          _buildRow(tr('web.payment.transaction_id'), _transactionId!, icon: Icons.verified_rounded, isSuccessColor: true),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 22),

                  // ── Cost Breakdown ──────────────────────────────────
                  Row(
                    children: [
                      Icon(Icons.receipt_long_rounded, size: 16, color: FixKaroDesignSystem.brandOrange),
                      SizedBox(width: 8),
                      Text(
                        tr('web.payment.cost_breakdown'),
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.bold,
                          color: FixKaroDesignSystem.brandNavy,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Builder(
                    builder: (context) {
                      final base = widget.booking.basePrice;
                      final discount = widget.booking.discountAmount;
                      final fee = widget.booking.expressFee;
                      final tax = widget.booking.tax;
                      final total = widget.booking.totalPrice;

                      return Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusMd),
                          border: Border.all(color: FixKaroDesignSystem.cardBorder),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _buildPriceRow(tr('web.payment.service_base_fee'), '₹${base.toStringAsFixed(2)}'),
                            if (discount > 0)
                              _buildPriceRow(tr('web.payment.discount_applied'), '-₹${discount.toStringAsFixed(2)}', isDiscount: true),
                            if (fee > 0)
                              _buildPriceRow(tr('web.payment.express_fee'), '₹${fee.toStringAsFixed(2)}'),
                            _buildPriceRow(tr('web.payment.taxes_gst'), '₹${tax.toStringAsFixed(2)}'),
                            if (widget.booking.extraWork > 0)
                              _buildPriceRow(tr('web.payment.extra_work'), '₹${widget.booking.extraWork.toStringAsFixed(2)}'),
                            const Divider(color: FixKaroDesignSystem.cardBorder, height: 22),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        tr('web.payment.total_amount'),
                                        style: TextStyle(
                                          color: FixKaroDesignSystem.brandNavy,
                                          fontSize: 15,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                      Text(
                                        tr('web.payment.inclusive_of_all_applicable_taxes'),
                                        style: TextStyle(
                                          color: FixKaroDesignSystem.mutedBrown,
                                          fontSize: 11,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                                  decoration: BoxDecoration(
                                    color: FixKaroDesignSystem.heroSurface,
                                    borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusSm),
                                    border: Border.all(color: FixKaroDesignSystem.cardBorder),
                                  ),
                                  child: Text(
                                    tr('web.payment.text', {'total': total.toStringAsFixed(2)}),
                                    style: const TextStyle(
                                      color: FixKaroDesignSystem.brandNavy,
                                      fontSize: 19,
                                      fontWeight: FontWeight.w900,
                                      letterSpacing: -0.3,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                  const SizedBox(height: 20),

                  // ── Payment Methods Selection (when not paid) ───────
                  if (cashClaimed)
                    Text(
                      CashPaymentRecorder.isUnanswered(widget.booking.id)
                          ? tr('cash_claim_unanswered')
                          : tr('active_booking_tracking.cash_waiting_confirm', {'totalPrice': widget.booking.totalPrice.toStringAsFixed(2)}),
                      key: const Key('web_payment_cash_claimed'),
                    ),
                  if (!_isPaid && !cashClaimed) ...[
                    Text(
                      tr('web.payment.select_payment_method'),
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.bold,
                        color: FixKaroDesignSystem.brandNavy,
                      ),
                    ),
                    const SizedBox(height: 10),
                    if (isMobile)
                      Column(
                        children: [
                          _buildPaymentMethodCard(
                            index: 0,
                            icon: Icons.flash_on_rounded,
                            title: tr('web.payment.instant_gateway'),
                            subtitle: tr('web.payment.upi_card_netbanking'),
                          ),
                          const SizedBox(height: 8),
                          _buildPaymentMethodCard(
                            index: 1,
                            icon: Icons.qr_code_2_rounded,
                            title: tr('web.payment.upi_qr'),
                            subtitle: tr('web.payment.desktop_any_app'),
                          ),
                        ],
                      )
                    else
                      Row(
                        children: [
                          Expanded(
                            child: _buildPaymentMethodCard(
                              index: 0,
                              icon: Icons.flash_on_rounded,
                              title: tr('web.payment.instant_gateway'),
                              subtitle: tr('web.payment.upi_card_netbanking'),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: _buildPaymentMethodCard(
                              index: 1,
                              icon: Icons.qr_code_2_rounded,
                              title: tr('web.payment.upi_qr'),
                              subtitle: tr('web.payment.desktop_any_app'),
                            ),
                          ),
                        ],
                      ),
                    const SizedBox(height: 20),
                  ],

                  // ── Error Banner ────────────────────────────────────
                  if (_errorMessage != null) ...[
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: FixKaroDesignSystem.errorRose.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusSm),
                        border: Border.all(color: FixKaroDesignSystem.errorRose.withValues(alpha: 0.3)),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.error_outline_rounded, color: FixKaroDesignSystem.errorRose, size: 18),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              _errorMessage!,
                              style: const TextStyle(color: FixKaroDesignSystem.errorRose, fontSize: 12),
                            ),
                          ),
                          GestureDetector(
                            onTap: () => setState(() => _errorMessage = null),
                            child: const Icon(Icons.close_rounded, color: FixKaroDesignSystem.errorRose, size: 16),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 8),
                    if (_phase == 'failure' && !cashClaimed)
                      SizedBox(
                        width: double.infinity,
                        child: TextButton.icon(
                          onPressed: () => setState(() {
                            _phase = 'idle';
                            _errorMessage = null;
                          }),
                          icon: const Icon(Icons.refresh_rounded, size: 16),
                          label: Text(tr('web.payment.retry_payment'), style: TextStyle(fontWeight: FontWeight.bold)),
                          style: TextButton.styleFrom(foregroundColor: FixKaroDesignSystem.errorRose),
                        ),
                      ),
                    const SizedBox(height: 12),
                  ],

                  // ── Pay / Done Actions ──────────────────────────────
                  if (!_isPaid && !cashClaimed) ...[
                    SizedBox(
                      width: double.infinity,
                      height: 48,
                      child: ElevatedButton.icon(
                        onPressed: _isProcessing
                            ? null
                            : _handlePay,
                        icon: _isProcessing
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                              )
                            : const Icon(Icons.lock_outline_rounded, size: 18),
                        label: Text(_isProcessing
                            ? _phaseLabel
                            : tr('web.payment.pay_amount', {'amount': (widget.booking.totalPrice > 0 ? widget.booking.totalPrice : (widget.booking.basePrice + widget.booking.serviceFee + widget.booking.tax)).toStringAsFixed(2)})),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: FixKaroDesignSystem.brandOrange,
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusSm)),
                          elevation: 2,
                          shadowColor: FixKaroDesignSystem.brandOrange.withValues(alpha: 0.4),
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    const SizedBox(height: 14),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.shield_outlined, size: 14, color: FixKaroDesignSystem.successGreen),
                        SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            tr('web.payment.secured_with_256_bit_ssl'),
                            textAlign: TextAlign.center,
                            style: TextStyle(color: FixKaroDesignSystem.mutedBrown, fontSize: 10),
                          ),
                        ),
                      ],
                    ),
                  ] else ...[
                    SizedBox(
                      width: double.infinity,
                      height: 48,
                      child: ElevatedButton(
                        onPressed: widget.onBack,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: FixKaroDesignSystem.brandNavy,
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusSm)),
                          elevation: 2,
                        ),
                        child: Text(tr('web.payment.back_to_my_bookings'), style: TextStyle(fontWeight: FontWeight.bold)),
                      ),
                    ),
                    const SizedBox(height: 10),
                    if (_isPaid)
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        onPressed: () {
                          Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => CustomerInvoiceView(booking: widget.booking),
                            ),
                          );
                        },
                        icon: const Icon(Icons.receipt_long_rounded, size: 16),
                        label: Text(
                          tr('web.payment.view_receipt'),
                          overflow: TextOverflow.ellipsis,
                          maxLines: 1,
                        ),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: FixKaroDesignSystem.brandNavy,
                          side: const BorderSide(color: FixKaroDesignSystem.cardBorder),
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusSm)),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildPaymentMethodCard({
    required int index,
    required IconData icon,
    required String title,
    required String subtitle,
  }) {
    final isSelected = _selectedMethodIndex == index;

    return InkWell(
      onTap: _isProcessing ? null : () => setState(() => _selectedMethodIndex = index),
      borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusSm),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: isSelected ? FixKaroDesignSystem.brandOrange.withValues(alpha: 0.06) : Colors.white,
          borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusSm),
          border: Border.all(
            color: isSelected ? FixKaroDesignSystem.brandOrange : FixKaroDesignSystem.cardBorder,
            width: isSelected ? 1.6 : 1.0,
          ),
          boxShadow: isSelected
              ? [
                  BoxShadow(
                    color: FixKaroDesignSystem.brandOrange.withValues(alpha: 0.15),
                    blurRadius: 8,
                    offset: const Offset(0, 2),
                  )
                ]
              : null,
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: isSelected ? FixKaroDesignSystem.brandOrange : FixKaroDesignSystem.heroSurface,
                borderRadius: BorderRadius.circular(FixKaroDesignSystem.radiusSm),
              ),
              child: Icon(
                icon,
                size: 16,
                color: isSelected ? Colors.white : FixKaroDesignSystem.brandNavy,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: isSelected ? FontWeight.bold : FontWeight.w600,
                      color: isSelected ? FixKaroDesignSystem.brandOrange : FixKaroDesignSystem.brandNavy,
                    ),
                  ),
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 10,
                      color: FixKaroDesignSystem.mutedBrown,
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

  Widget _buildRow(String label, String value, {IconData? icon, bool isSuccessColor = false, bool isCopyable = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 14, color: isSuccessColor ? FixKaroDesignSystem.successGreen : FixKaroDesignSystem.brandOrange),
            const SizedBox(width: 6),
          ],
          Text(
            label,
            style: const TextStyle(color: FixKaroDesignSystem.mutedBrown, fontSize: 12),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Row(
              mainAxisAlignment: MainAxisAlignment.end,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Text(
                    value,
                    textAlign: TextAlign.right,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: isSuccessColor ? FixKaroDesignSystem.successGreen : FixKaroDesignSystem.brandNavy,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                if (isCopyable) ...[
                  const SizedBox(width: 4),
                  InkWell(
                    onTap: () {
                      Clipboard.setData(ClipboardData(text: value));
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text(tr('web.payment.copied_to_clipboard'))),
                      );
                    },
                    child: const Icon(Icons.copy_rounded, size: 12, color: FixKaroDesignSystem.mutedBrown),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPriceRow(String label, String price, {bool isDiscount = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                color: isDiscount ? FixKaroDesignSystem.successGreen : FixKaroDesignSystem.mutedBrown,
                fontSize: 13,
                fontWeight: isDiscount ? FontWeight.w600 : FontWeight.normal,
              ),
            ),
          ),
          Text(
            price,
            style: TextStyle(
              color: isDiscount ? FixKaroDesignSystem.successGreen : FixKaroDesignSystem.brandNavy,
              fontSize: 13,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}
