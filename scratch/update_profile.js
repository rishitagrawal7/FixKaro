const fs = require('fs');

let c = fs.readFileSync('lib/features/customer_web/presentation/views/customer_web_profile_view.dart', 'utf8');

c = c.replace(
  "import '../widgets/customer_web_responsive_container.dart';",
  "import '../widgets/customer_web_responsive_container.dart';\r\nimport '../../../../core/services/storage_service.dart';\r\nimport 'customer_web_referral_modal.dart';"
);

c = c.replace(
  "class _CustomerWebProfileViewState extends State<CustomerWebProfileView> {",
  `class _CustomerWebProfileViewState extends State<CustomerWebProfileView> {
  bool _isPhoneMasked = true;

  String _maskPhone(String phone) {
    if (phone.length <= 4) return phone;
    final last4 = phone.substring(phone.length - 4);
    return '+91 ••••• •$last4';
  }

  void _showGstDetailsDialog() {
    final currentGst = FixKaroStorageService.instance.getString('user_gstin') ?? '';
    final controller = TextEditingController(text: currentGst);
    final formKey = GlobalKey<FormState>();

    showDialog(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: FixKaroDesignSystem.cardSurface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: const BorderSide(color: FixKaroDesignSystem.cardBorder),
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440),
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Form(
              key: formKey,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        'Corporate / GSTIN Details',
                        style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: FixKaroTheme.carbonBlack),
                      ),
                      IconButton(
                        icon: const Icon(Icons.close, color: FixKaroTheme.mutedText),
                        onPressed: () => Navigator.of(ctx).pop(),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'Save your 15-character GST identification number for automated business invoicing.',
                    style: TextStyle(fontSize: 12, color: FixKaroTheme.mutedText, height: 1.4),
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: controller,
                    textCapitalization: TextCapitalization.characters,
                    maxLength: 15,
                    style: const TextStyle(fontSize: 13, letterSpacing: 1.2, color: FixKaroTheme.carbonBlack),
                    decoration: InputDecoration(
                      labelText: 'GSTIN',
                      hintText: 'e.g. 29ABCDE1234F1Z5',
                      filled: true,
                      fillColor: FixKaroDesignSystem.ivoryMist,
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                    validator: (val) {
                      if (val == null || val.trim().isEmpty) return null;
                      final regex = RegExp(r'^[0-9]{2}[A-Z]{5}[0-9]{4}[A-Z]{1}[1-9A-Z]{1}Z[0-9A-Z]{1}$');
                      if (!regex.hasMatch(val.trim())) return 'Invalid GSTIN format (15 characters)';
                      return null;
                    },
                  ),
                  const SizedBox(height: 16),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      TextButton(
                        onPressed: () => Navigator.of(ctx).pop(),
                        child: const Text('Cancel', style: TextStyle(color: FixKaroTheme.mutedText)),
                      ),
                      const SizedBox(width: 8),
                      ElevatedButton(
                        onPressed: () {
                          if (formKey.currentState?.validate() == true) {
                            FixKaroStorageService.instance.setString('user_gstin', controller.text.trim().toUpperCase());
                            setState(() {});
                            Navigator.of(ctx).pop();
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(content: Text('GSTIN details updated successfully!')),
                            );
                          }
                        },
                        style: ElevatedButton.styleFrom(
                          backgroundColor: FixKaroTheme.carbonBlack,
                          foregroundColor: Colors.white,
                        ),
                        child: const Text('Save Details'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }`
);

// Phone masking in header
c = c.replace(
  `Text(
                                profile.phone.isNotEmpty ? profile.phone : 'Phone not set',
                                style: const TextStyle(color: FixKaroTheme.softFawn, fontSize: 13, fontWeight: FontWeight.w600),
                              ),`,
  `Row(
                                children: [
                                  Text(
                                    profile.phone.isNotEmpty
                                        ? (_isPhoneMasked ? _maskPhone(profile.phone) : profile.phone)
                                        : 'Phone not set',
                                    style: const TextStyle(color: FixKaroTheme.softFawn, fontSize: 13, fontWeight: FontWeight.w600),
                                  ),
                                  if (profile.phone.isNotEmpty) ...[
                                    const SizedBox(width: 6),
                                    InkWell(
                                      onTap: () => setState(() => _isPhoneMasked = !_isPhoneMasked),
                                      child: Icon(
                                        _isPhoneMasked ? Icons.visibility_outlined : Icons.visibility_off_outlined,
                                        size: 15,
                                        color: FixKaroTheme.mutedText,
                                      ),
                                    ),
                                  ],
                                ],
                              ),`
);

// Refer & Earn and GST Tiles
const targetTile = `              // Loyalty Rewards Tile
              ListTile(
                onTap: () => CustomerWebLoyaltyModal.show(context),`;

const newTiles = `              // Refer & Earn Tile
              ListTile(
                onTap: () => CustomerWebReferralModal.show(context),
                leading: Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: FixKaroTheme.softFawn.withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(Icons.card_giftcard_rounded, color: FixKaroTheme.carbonBlack, size: 20),
                ),
                title: const Text('Refer & Earn Rewards', style: TextStyle(color: FixKaroTheme.carbonBlack, fontWeight: FontWeight.bold, fontSize: 14)),
                subtitle: const Text('Give ₹50, Get ₹100 for every friend on first repair visit', style: TextStyle(color: FixKaroTheme.mutedText, fontSize: 12)),
                trailing: const Icon(Icons.chevron_right_rounded, color: FixKaroTheme.mutedText),
                tileColor: FixKaroDesignSystem.cardSurface,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                  side: const BorderSide(color: FixKaroDesignSystem.cardBorder),
                ),
              ),
              const SizedBox(height: 10),

              // Corporate / GSTIN Tile
              ListTile(
                onTap: _showGstDetailsDialog,
                leading: Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: FixKaroDesignSystem.successGreen.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(Icons.business_center_outlined, color: FixKaroDesignSystem.successGreen, size: 20),
                ),
                title: const Text('Corporate / GST Billing Info', style: TextStyle(color: FixKaroTheme.carbonBlack, fontWeight: FontWeight.bold, fontSize: 14)),
                subtitle: Text(
                  FixKaroStorageService.instance.getString('user_gstin')?.isNotEmpty == true
                      ? 'GSTIN: \${FixKaroStorageService.instance.getString("user_gstin")}'
                      : 'Add GSTIN for business tax invoices',
                  style: const TextStyle(color: FixKaroTheme.mutedText, fontSize: 12),
                ),
                trailing: const Icon(Icons.chevron_right_rounded, color: FixKaroTheme.mutedText),
                tileColor: FixKaroDesignSystem.cardSurface,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                  side: const BorderSide(color: FixKaroDesignSystem.cardBorder),
                ),
              ),
              const SizedBox(height: 10),

              // Loyalty Rewards Tile
              ListTile(
                onTap: () => CustomerWebLoyaltyModal.show(context),`;

c = c.replace(targetTile, newTiles);

fs.writeFileSync('lib/features/customer_web/presentation/views/customer_web_profile_view.dart', c);
console.log('Profile view updated successfully!');
