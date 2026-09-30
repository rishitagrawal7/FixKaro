const fs = require('fs');

let c = fs.readFileSync('lib/features/customer_web/presentation/views/customer_web_membership_modal.dart', 'utf8');

// Add free trial banner before plan selection header
const targetBanner = `              const Text(
                'Select Annual Protection Plan (AMC)',`;

const newBanner = `              // ── Feature 22: Free Trial Banner ───────────────────────
              Container(
                margin: const EdgeInsets.only(bottom: 14),
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: BoxDecoration(
                  color: FixKaroTheme.softFawn.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: FixKaroTheme.softFawn.withValues(alpha: 0.4)),
                ),
                child: const Row(
                  children: [
                    Icon(Icons.bolt_rounded, color: FixKaroTheme.carbonBlack, size: 18),
                    SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        '14-Day Satisfaction Guarantee: Cancel anytime for 100% money-back refund.',
                        style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: FixKaroTheme.carbonBlack),
                      ),
                    ),
                  ],
                ),
              ),

              const Text(
                'Select Annual Protection Plan (AMC)',`;

c = c.replace(targetBanner, newBanner);

// Add Most Popular badge on Pro plan
const targetTitle = `                                  Flexible(
                                    child: Text(
                                      plan.name,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: FixKaroTheme.carbonBlack),
                                    ),
                                  ),`;

const newTitle = `                                  Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Flexible(
                                        child: Text(
                                          plan.name,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: FixKaroTheme.carbonBlack),
                                        ),
                                      ),
                                      if (plan.name.toLowerCase().contains('pro')) ...[
                                        const SizedBox(width: 8),
                                        Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                          decoration: BoxDecoration(
                                            color: FixKaroDesignSystem.warningAmber,
                                            borderRadius: BorderRadius.circular(4),
                                          ),
                                          child: const Text('MOST POPULAR', style: TextStyle(fontSize: 9, fontWeight: FontWeight.w900, color: Colors.black)),
                                        ),
                                      ],
                                    ],
                                  ),`;

c = c.replace(targetTitle, newTitle);

// Add FAQ accordion at bottom
const targetBottom = `                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );`;

const newBottom = `                  },
                ),
              ),
              const SizedBox(height: 12),

              // ── Feature 22: FAQ Accordion ────────────────────────────
              Container(
                decoration: BoxDecoration(
                  color: FixKaroDesignSystem.ivoryMist,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: FixKaroDesignSystem.cardBorder),
                ),
                child: const ExpansionTile(
                  dense: true,
                  title: Text('Frequently Asked Questions (AMC)', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: FixKaroTheme.carbonBlack)),
                  children: [
                    Padding(
                      padding: EdgeInsets.fromLTRB(16, 0, 16, 12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Q: How are free inspection visits redeemed?', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: FixKaroTheme.carbonBlack)),
                          Text('A: Free visit passes apply automatically at checkout when scheduling eligible repairs.', style: TextStyle(fontSize: 11, color: FixKaroTheme.mutedText)),
                          SizedBox(height: 8),
                          Text('Q: Can I cancel my AMC plan?', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: FixKaroTheme.carbonBlack)),
                          Text('A: Yes, you can cancel within 14 days for a full refund or anytime for a prorated wallet credit.', style: TextStyle(fontSize: 11, color: FixKaroTheme.mutedText)),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );`;

c = c.replace(targetBottom, newBottom);

fs.writeFileSync('lib/features/customer_web/presentation/views/customer_web_membership_modal.dart', c);
console.log('Membership modal updated!');
