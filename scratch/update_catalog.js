const fs = require('fs');

let c = fs.readFileSync('lib/features/customer_web/presentation/views/customer_web_catalog_view.dart', 'utf8');

c = c.replace(
  "import 'customer_web_cart_modal.dart';",
  "import 'customer_web_cart_modal.dart';\r\nimport '../../../../features/booking/domain/pricing_engine.dart';"
);

c = c.replace(
  "String _selectedSort = 'popularity';",
  `String _selectedSort = 'popularity';
  double? _minRating;
  double? _maxPrice;
  String? _durationFilter;

  int _parseDurationMinutes(String raw) {
    final match = RegExp(r'(\\d+)').firstMatch(raw);
    if (match != null) {
      var val = int.parse(match.group(1)!);
      if (raw.toLowerCase().contains('hr') || raw.toLowerCase().contains('hour')) val *= 60;
      return val;
    }
    return 60;
  }`
);

c = c.replace(
  "return matchesCategory && matchesQuery;\r\n    }).toList()",
  `final price = PricingEngine.parsePriceString(s.price);
      final matchesPrice = _maxPrice == null || price <= _maxPrice!;
      final matchesRating = _minRating == null || s.rating >= _minRating!;
      final durationMins = _parseDurationMinutes(s.duration);
      final matchesDuration = _durationFilter == null ||
          (_durationFilter == '< 60m' ? durationMins <= 60 : durationMins > 60);

      return matchesCategory && matchesQuery && matchesPrice && matchesRating && matchesDuration;
    }).toList()`
);

c = c.replace(
  `        if (_selectedSort == 'rating') {
          return b.rating.compareTo(a.rating);
        }
        return 0;`,
  `        if (_selectedSort == 'rating') {
          return b.rating.compareTo(a.rating);
        } else if (_selectedSort == 'price_asc') {
          return PricingEngine.parsePriceString(a.price).compareTo(PricingEngine.parsePriceString(b.price));
        } else if (_selectedSort == 'price_desc') {
          return PricingEngine.parsePriceString(b.price).compareTo(PricingEngine.parsePriceString(a.price));
        } else if (_selectedSort == 'fastest') {
          return _parseDurationMinutes(a.duration).compareTo(_parseDurationMinutes(b.duration));
        }
        return 0;`
);

c = c.replace(
  `items: const [
                        DropdownMenuItem(value: 'popularity', child: Text('Most Popular')),
                        DropdownMenuItem(value: 'rating', child: Text('Highest Rated')),
                      ],`,
  `items: const [
                        DropdownMenuItem(value: 'popularity', child: Text('Most Popular')),
                        DropdownMenuItem(value: 'rating', child: Text('Highest Rated')),
                        DropdownMenuItem(value: 'price_asc', child: Text('Price: Low to High')),
                        DropdownMenuItem(value: 'price_desc', child: Text('Price: High to Low')),
                        DropdownMenuItem(value: 'fastest', child: Text('Fastest Service')),
                      ],`
);

// Add filter bar below category chips
const categoryChipsEnd = `                }).toList(),
              ),
            ),
            const SizedBox(height: 28),`;

const filterBarCode = `                }).toList(),
              ),
            ),
            const SizedBox(height: 12),

            // ── Feature 19: Filter Options Row ──────────────────────
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  const Text('Filters:', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: FixKaroTheme.mutedText)),
                  const SizedBox(width: 8),
                  FilterChip(
                    label: const Text('★ 4.5+', style: TextStyle(fontSize: 11)),
                    selected: _minRating == 4.5,
                    onSelected: (val) => setState(() => _minRating = val ? 4.5 : null),
                    selectedColor: FixKaroTheme.softFawn,
                  ),
                  const SizedBox(width: 6),
                  FilterChip(
                    label: const Text('★ 4.0+', style: TextStyle(fontSize: 11)),
                    selected: _minRating == 4.0,
                    onSelected: (val) => setState(() => _minRating = val ? 4.0 : null),
                    selectedColor: FixKaroTheme.softFawn,
                  ),
                  const SizedBox(width: 6),
                  FilterChip(
                    label: const Text('Under ₹500', style: TextStyle(fontSize: 11)),
                    selected: _maxPrice == 500,
                    onSelected: (val) => setState(() => _maxPrice = val ? 500 : null),
                    selectedColor: FixKaroTheme.softFawn,
                  ),
                  const SizedBox(width: 6),
                  FilterChip(
                    label: const Text('Under ₹1000', style: TextStyle(fontSize: 11)),
                    selected: _maxPrice == 1000,
                    onSelected: (val) => setState(() => _maxPrice = val ? 1000 : null),
                    selectedColor: FixKaroTheme.softFawn,
                  ),
                  const SizedBox(width: 6),
                  FilterChip(
                    label: const Text('< 1 Hour', style: TextStyle(fontSize: 11)),
                    selected: _durationFilter == '< 60m',
                    onSelected: (val) => setState(() => _durationFilter = val ? '< 60m' : null),
                    selectedColor: FixKaroTheme.softFawn,
                  ),
                  if (_minRating != null || _maxPrice != null || _durationFilter != null) ...[
                    const SizedBox(width: 8),
                    TextButton.icon(
                      onPressed: () => setState(() {
                        _minRating = null;
                        _maxPrice = null;
                        _durationFilter = null;
                      }),
                      icon: const Icon(Icons.clear_all_rounded, size: 14, color: FixKaroDesignSystem.errorRose),
                      label: const Text('Reset', style: TextStyle(fontSize: 11, color: FixKaroDesignSystem.errorRose, fontWeight: FontWeight.bold)),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 20),`;

c = c.replace(categoryChipsEnd, filterBarCode);

fs.writeFileSync('lib/features/customer_web/presentation/views/customer_web_catalog_view.dart', c);
console.log('Catalog view updated successfully!');
