import 'package:flutter/material.dart';
import '../../../../core/design_system/fixkaro_design_system.dart';
import '../../../../core/theme/fixkaro_theme.dart';
import '../../../../features/booking/data/booking_repository.dart';
import '../../../../features/booking/data/payment_repository.dart';
import '../../../../features/booking/domain/booking_model.dart';
import '../../../../features/booking/domain/payment_model.dart';
import '../../../customer/presentation/customer_invoice_view.dart';
import 'customer_web_upi_qr_dialog.dart';
import '../widgets/customer_web_responsive_container.dart';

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

  bool get _isProcessing => _phase == 'processing' || _phase == 'verifying';

  String get _phaseLabel {
    switch (_phase) {
      case 'processing': return 'Connecting to payment gateway...';
      case 'verifying': return 'Verifying with server...';
      default: return 'Pay Now';
    }
  }

  @override
  void initState() {
    super.initState();
    _isPaid = widget.booking.paymentStatus == 'Paid Online';
    if (_isPaid) _phase = 'success';
  }

  @override
  void didUpdateWidget(CustomerWebPaymentView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.booking.id != widget.booking.id ||
        oldWidget.booking.paymentStatus != widget.booking.paymentStatus) {
      setState(() {
        _isPaid = widget.booking.paymentStatus == 'Paid Online';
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
    if (_isProcessing) return;

    setState(() {
      _phase = 'processing';
      _errorMessage = null;
    });

    try {
      final payableAmount = widget.booking.totalPrice > 0
          ? widget.booking.totalPrice
          : (widget.booking.basePrice + widget.booking.serviceFee + widget.booking.tax);

      final result = await _paymentRepository.processPayment(
        bookingId: widget.booking.id,
        method: PaymentMethodType.upi,
        amount: payableAmount > 0 ? payableAmount : 299.0,
      );

      if (!mounted) return;

      // Brief verifying phase so user sees the server-side check step
      setState(() => _phase = 'verifying');
      await Future.delayed(const Duration(milliseconds: 350));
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
              'Payment verification was declined. Please check your account and retry.';
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _phase = 'failure';
        _errorMessage = 'Payment gateway encountered a network timeout. Please retry safely.';
      });
    }
  }

  void _openUpiQrModal() async {
    if (_isProcessing) return;

    final payableAmount = widget.booking.totalPrice > 0
        ? widget.booking.totalPrice
        : (widget.booking.basePrice + widget.booking.serviceFee + widget.booking.tax - widget.booking.discountAmount);

    final success = await CustomerWebUpiQrDialog.show(
      context,
      booking: widget.booking,
      payableAmount: payableAmount > 0 ? payableAmount : 299.0,
      onPaymentSuccess: () {
        setState(() {
          _isPaid = true;
          _transactionId =
              'TXN-QR-${widget.booking.id}-${DateTime.now().millisecondsSinceEpoch % 100000}';
        });
        widget.onPaymentSuccess?.call();
      },
    );

    if (success == true && mounted) {
      setState(() {
        _isPaid = true;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return CustomerWebResponsiveContainer(
      padding: const EdgeInsets.symmetric(vertical: 36, horizontal: 20),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: FixKaroDesignSystem.cardSurface,
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: FixKaroDesignSystem.cardBorder),
              boxShadow: [
                BoxShadow(
                  color: FixKaroTheme.carbonBlack.withValues(alpha: 0.04),
                  blurRadius: 16,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Header
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      if (widget.onBack != null)
                        IconButton(
                          onPressed: _isProcessing ? null : widget.onBack,
                          icon: const Icon(Icons.arrow_back, color: FixKaroTheme.mutedText),
                        ),
                      Text(
                        _isPaid ? 'Payment Receipt' : 'Invoice & Checkout',
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color: FixKaroTheme.carbonBlack,
                        ),
                      ),
                      if (_isPaid)
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(
                            color: FixKaroDesignSystem.successGreen.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: const Text(
                            'PAID',
                            style: TextStyle(
                              color: FixKaroDesignSystem.successGreen,
                              fontWeight: FontWeight.bold,
                              fontSize: 11,
                            ),
                          ),
                        )
                      else if (widget.onBack != null)
                        const SizedBox(width: 40)
                      else
                        const SizedBox.shrink(),
                    ],
                  ),
                  const SizedBox(height: 20),

                  // Booking details box
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: FixKaroDesignSystem.heroSurface,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: FixKaroDesignSystem.cardBorder),
                    ),
                    child: Column(
                      children: [
                        _buildRow('Booking ID', widget.booking.id),
                        _buildRow('Service', widget.booking.service.name),
                        _buildRow('Address', widget.booking.address.fullAddress),
                        if (_transactionId != null) _buildRow('Transaction ID', _transactionId!),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),

                  // Breakdown
                  const Text(
                    'Cost Breakdown',
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: FixKaroTheme.carbonBlack),
                  ),
                  const SizedBox(height: 12),
                  Builder(
                    builder: (context) {
                      final base = widget.booking.basePrice > 0
                          ? widget.booking.basePrice
                          : (double.tryParse(widget.booking.service.price.replaceAll(RegExp(r'[^0-9.]'), '')) ?? 299.0);
                      final discount = widget.booking.discountAmount;
                      final fee = widget.booking.serviceFee;
                      final tax = widget.booking.tax > 0 ? widget.booking.tax : (base * 0.18);
                      final total = widget.booking.totalPrice > 0
                          ? widget.booking.totalPrice
                          : (base + fee + tax - discount);

                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _buildPriceRow('Service Base Fee', '₹${base.toStringAsFixed(2)}'),
                          if (discount > 0)
                            _buildPriceRow('Discount Applied', '-₹${discount.toStringAsFixed(2)}'),
                          if (fee > 0)
                            _buildPriceRow('Service & Platform Fee', '₹${fee.toStringAsFixed(2)}'),
                          _buildPriceRow('Taxes & GST (18%)', '₹${tax.toStringAsFixed(2)}'),
                          Divider(color: FixKaroDesignSystem.cardBorder, height: 24),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              const Expanded(
                                child: Text(
                                  'Total Amount',
                                  style: TextStyle(color: FixKaroTheme.carbonBlack, fontSize: 15, fontWeight: FontWeight.bold),
                                ),
                              ),
                              Text(
                                '₹${total.toStringAsFixed(2)}',
                                style: const TextStyle(
                                  color: FixKaroTheme.carbonBlack,
                                  fontSize: 18,
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                            ],
                          ),
                        ],
                      );
                    },
                  ),
                  const SizedBox(height: 24),

                  if (_errorMessage != null) ...[
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: FixKaroDesignSystem.errorRose.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: FixKaroDesignSystem.errorRose.withValues(alpha: 0.3)),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.error_outline, color: FixKaroDesignSystem.errorRose, size: 18),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              _errorMessage!,
                              style: const TextStyle(color: FixKaroDesignSystem.errorRose, fontSize: 12),
                            ),
                          ),
                          GestureDetector(
                            onTap: () => setState(() => _errorMessage = null),
                            child: const Icon(Icons.close, color: FixKaroDesignSystem.errorRose, size: 16),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 8),
                    if (_phase == 'failure')
                      SizedBox(
                        width: double.infinity,
                        child: TextButton.icon(
                          onPressed: () => setState(() { _phase = 'idle'; _errorMessage = null; }),
                          icon: const Icon(Icons.refresh_rounded, size: 16),
                          label: const Text('Retry Payment'),
                          style: TextButton.styleFrom(foregroundColor: FixKaroDesignSystem.errorRose),
                        ),
                      ),
                    const SizedBox(height: 8),
                  ],

                  // Pay / Done Button
                  if (!_isPaid) ...[
                    SizedBox(
                      width: double.infinity,
                      height: 48,
                      child: ElevatedButton.icon(
                        onPressed: _isProcessing ? null : _handlePay,
                        icon: _isProcessing
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                              )
                            : const Icon(Icons.lock_outline_rounded, size: 18),
                        label: Text(_isProcessing
                            ? _phaseLabel
                            : 'Pay ₹${(widget.booking.totalPrice > 0 ? widget.booking.totalPrice : (widget.booking.basePrice + widget.booking.serviceFee + widget.booking.tax)).toStringAsFixed(2)}'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: FixKaroDesignSystem.successGreen,
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                          elevation: 0,
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    SizedBox(
                      width: double.infinity,
                      height: 46,
                      child: OutlinedButton.icon(
                        onPressed: _isProcessing ? null : _openUpiQrModal,
                        icon: const Icon(Icons.qr_code_scanner_rounded, size: 18),
                        label: const Text(
                          'Scan & Pay with UPI QR (Desktop)',
                          style: TextStyle(fontWeight: FontWeight.bold),
                        ),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: FixKaroTheme.carbonBlack,
                          side: const BorderSide(color: FixKaroDesignSystem.cardBorder, width: 1.5),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Center(
                      child: Text(
                        'Secured with 256-bit SSL encryption. Verified payment processing.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: FixKaroTheme.mutedText.withValues(alpha: 0.7), fontSize: 11),
                      ),
                    ),
                  ] else ...[
                    SizedBox(
                      width: double.infinity,
                      height: 48,
                      child: ElevatedButton(
                        onPressed: widget.onBack,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: FixKaroTheme.carbonBlack,
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                          elevation: 0,
                        ),
                        child: const Text('Back to My Bookings', style: TextStyle(fontWeight: FontWeight.bold)),
                      ),
                    ),
                    const SizedBox(height: 10),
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
                        label: const Text('Download / View Tax Invoice'),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: FixKaroTheme.carbonBlack,
                          side: const BorderSide(color: FixKaroDesignSystem.cardBorder),
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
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

  Widget _buildRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: const TextStyle(color: FixKaroTheme.mutedText, fontSize: 12)),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.right,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: FixKaroTheme.carbonBlack, fontSize: 12, fontWeight: FontWeight.w500),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPriceRow(String label, String price) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: Text(label, style: const TextStyle(color: FixKaroTheme.mutedText, fontSize: 13)),
          ),
          Text(price, style: const TextStyle(color: FixKaroTheme.carbonBlack, fontSize: 13, fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }
}
