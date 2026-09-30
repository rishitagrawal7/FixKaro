import '../../booking/domain/pricing_engine.dart';
import '../../home/data/home_repository.dart';

class CartItem {
  const CartItem({
    required this.id,
    required this.service,
    this.selectedOption = 'Standard Service',
    this.customNote,
    this.quantity = 1,
    required this.unitPrice,
    required this.addedAt,
    this.preferredSlot,
    this.assignedProfessionalId,
    this.isSavedForLater = false,
  });

  final String id;
  final PopularService service;
  final String selectedOption;
  final String? customNote;
  final int quantity;
  final double unitPrice;
  final DateTime addedAt;

  // Flexible marketplace dispatch fields
  final String? preferredSlot;
  final String? assignedProfessionalId;

  /// Item stays in cart but is visually dimmed — user saved it for later.
  final bool isSavedForLater;

  String get categoryId => service.categoryId;
  String get estimatedDuration => service.duration;

  double get itemTotal => double.parse((unitPrice * quantity).toStringAsFixed(2));

  CartItem copyWith({
    String? id,
    PopularService? service,
    String? selectedOption,
    String? customNote,
    int? quantity,
    double? unitPrice,
    DateTime? addedAt,
    String? preferredSlot,
    String? assignedProfessionalId,
    bool? isSavedForLater,
  }) {
    return CartItem(
      id: id ?? this.id,
      service: service ?? this.service,
      selectedOption: selectedOption ?? this.selectedOption,
      customNote: customNote ?? this.customNote,
      quantity: quantity ?? this.quantity,
      unitPrice: unitPrice ?? this.unitPrice,
      addedAt: addedAt ?? this.addedAt,
      preferredSlot: preferredSlot ?? this.preferredSlot,
      assignedProfessionalId:
          assignedProfessionalId ?? this.assignedProfessionalId,
      isSavedForLater: isSavedForLater ?? this.isSavedForLater,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'service': service.toJson(),
      'selectedOption': selectedOption,
      'customNote': customNote,
      'quantity': quantity,
      'unitPrice': unitPrice,
      'addedAt': addedAt.toIso8601String(),
      'preferredSlot': preferredSlot,
      'assignedProfessionalId': assignedProfessionalId,
      'isSavedForLater': isSavedForLater,
    };
  }

  factory CartItem.fromJson(Map<String, dynamic> json) {
    final service = PopularService.fromJson(
      json['service'] as Map<String, dynamic>? ?? {},
    );
    final fallbackPrice = PricingEngine.parsePriceString(service.price);
    return CartItem(
      id: json['id'] as String? ?? service.id,
      service: service,
      selectedOption: json['selectedOption'] as String? ?? 'Standard Service',
      customNote: json['customNote'] as String?,
      quantity: (json['quantity'] as num?)?.toInt() ?? 1,
      unitPrice: (json['unitPrice'] as num?)?.toDouble() ?? fallbackPrice,
      addedAt: json['addedAt'] != null
          ? DateTime.parse(json['addedAt'] as String)
          : DateTime.now(),
      preferredSlot: json['preferredSlot'] as String?,
      assignedProfessionalId: json['assignedProfessionalId'] as String?,
      isSavedForLater: json['isSavedForLater'] as bool? ?? false,
    );
  }
}
