const fs = require('fs');

let c = fs.readFileSync('lib/features/customer_web/presentation/views/customer_web_loyalty_modal.dart', 'utf8');

const targetProgress = `                        const ClipRRect(
                          borderRadius: BorderRadius.all(Radius.circular(4)),
                          child: LinearProgressIndicator(
                            value: 0.55,
                            backgroundColor: Colors.white24,
                            valueColor: AlwaysStoppedAnimation<Color>(FixKaroDesignSystem.warningAmber),
                            minHeight: 6,
                          ),
                        ),
                        const SizedBox(height: 6),
                        const Text(
                          '450 pts to reach GOLD tier • Redeem 1 Pt = ₹1 on booking checkout',
                          style: TextStyle(fontSize: 11, color: Colors.white70),
                        ),`;

const newProgress = `                        Builder(
                          builder: (context) {
                            double progress = 0.2;
                            String nextTier = 'Silver';
                            int needed = 1000 - points;
                            if (points < 1000) {
                              progress = (points / 1000).clamp(0.05, 1.0);
                              nextTier = 'Silver';
                              needed = 1000 - points;
                            } else if (points < 5000) {
                              progress = ((points - 1000) / 4000).clamp(0.05, 1.0);
                              nextTier = 'Gold';
                              needed = 5000 - points;
                            } else if (points < 10000) {
                              progress = ((points - 5000) / 5000).clamp(0.05, 1.0);
                              nextTier = 'Platinum';
                              needed = 10000 - points;
                            } else {
                              progress = 1.0;
                              nextTier = 'Top Platinum';
                              needed = 0;
                            }

                            return Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                ClipRRect(
                                  borderRadius: const BorderRadius.all(Radius.circular(4)),
                                  child: LinearProgressIndicator(
                                    value: progress,
                                    backgroundColor: Colors.white24,
                                    valueColor: const AlwaysStoppedAnimation<Color>(FixKaroDesignSystem.warningAmber),
                                    minHeight: 6,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  needed > 0
                                      ? '$needed pts to reach $nextTier tier • Redeem 1 Coin = ₹1 discount'
                                      : 'You have reached the maximum loyalty status! • 1 Coin = ₹1',
                                  style: const TextStyle(fontSize: 11, color: Colors.white70),
                                ),
                              ],
                            );
                          },
                        ),`;

c = c.replace(targetProgress, newProgress);

// Add How to Earn section and Expiry notice
const targetLedger = `              const Text('Points Activity Ledger', style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: FixKaroTheme.carbonBlack)),`;

const newLedger = `              // ── Feature 23: How to Earn Section ─────────────────────
              Container(
                margin: const EdgeInsets.only(bottom: 14),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: FixKaroDesignSystem.ivoryMist,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: FixKaroDesignSystem.cardBorder),
                ),
                child: const Row(
                  mainAxisAlignment: MainAxisAlignment.spaceAround,
                  children: [
                    Row(
                      children: [
                        Icon(Icons.build_circle_outlined, size: 16, color: FixKaroTheme.carbonBlack),
                        SizedBox(width: 4),
                        Text('+10 / Booking', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: FixKaroTheme.carbonBlack)),
                      ],
                    ),
                    Row(
                      children: [
                        Icon(Icons.rate_review_outlined, size: 16, color: FixKaroDesignSystem.warningAmber),
                        SizedBox(width: 4),
                        Text('+50 / Review', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: FixKaroTheme.carbonBlack)),
                      ],
                    ),
                    Row(
                      children: [
                        Icon(Icons.group_add_outlined, size: 16, color: FixKaroDesignSystem.successGreen),
                        SizedBox(width: 4),
                        Text('+100 / Friend', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: FixKaroTheme.carbonBlack)),
                      ],
                    ),
                  ],
                ),
              ),

              const Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('Points Activity Ledger', style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: FixKaroTheme.carbonBlack)),
                  Text('Valid for 12 mos', style: TextStyle(fontSize: 11, color: FixKaroTheme.mutedText)),
                ],
              ),`;

c = c.replace(targetLedger, newLedger);

fs.writeFileSync('lib/features/customer_web/presentation/views/customer_web_loyalty_modal.dart', c);
console.log('Loyalty modal updated successfully!');
