const fs = require('fs');
const path = 'lib/features/home/presentation/home_screen.dart';
let content = fs.readFileSync(path, 'utf8');

const normalized = content.replace(/\r\n/g, '\n');
const searchBlock = `                                      Wrap(
                                        spacing: 10,
                                        runSpacing: 10,
                                        children: [
                                          _ValuePoint(
                                            icon: Icons.verified_user_rounded,
                                            title: FixKaroLocalization.tr(
                                              'verified',
                                            ),
                                            text: FixKaroLocalization.tr(
                                              'verified_desc',
                                            ),
                                          ),
                                          _ValuePoint(
                                            icon: Icons.lock_outline_rounded,
                                            title: FixKaroLocalization.tr(
                                              'secure',
                                            ),
                                            text: FixKaroLocalization.tr(
                                              'secure_desc',
                                            ),
                                          ),
                                          _ValuePoint(
                                            icon: Icons.currency_rupee_rounded,
                                            title: FixKaroLocalization.tr(
                                              'transparent',
                                            ),
                                            text: FixKaroLocalization.tr(
                                              'transparent_desc',
                                            ),
                                          ),
                                          _ValuePoint(
                                            icon: Icons.support_agent_rounded,
                                            title: FixKaroLocalization.tr(
                                              'support_24_7',
                                            ),
                                            text: FixKaroLocalization.tr(
                                              'support_desc',
                                            ),
                                          ),
                                        ],
                                      ),`;

const replaceBlock = `                                      GridView.count(
                                        crossAxisCount: 2,
                                        crossAxisSpacing: 10,
                                        mainAxisSpacing: 10,
                                        childAspectRatio: 1.05,
                                        shrinkWrap: true,
                                        physics: const NeverScrollableScrollPhysics(),
                                        children: [
                                          _ValuePoint(
                                            icon: Icons.verified_user_rounded,
                                            tag: 'Verified',
                                            title: FixKaroLocalization.tr('verified'),
                                            text: FixKaroLocalization.tr('verified_desc'),
                                          ),
                                          _ValuePoint(
                                            icon: Icons.currency_rupee_rounded,
                                            tag: 'Upfront',
                                            title: FixKaroLocalization.tr('transparent'),
                                            text: FixKaroLocalization.tr('transparent_desc'),
                                          ),
                                          _ValuePoint(
                                            icon: Icons.shield_rounded,
                                            tag: '30-Day',
                                            title: FixKaroLocalization.tr('secure'),
                                            text: FixKaroLocalization.tr('secure_desc'),
                                          ),
                                          _ValuePoint(
                                            icon: Icons.support_agent_rounded,
                                            tag: '24×7',
                                            title: FixKaroLocalization.tr('support_24_7'),
                                            text: FixKaroLocalization.tr('support_desc'),
                                          ),
                                        ],
                                      ),`;

if (normalized.includes(searchBlock)) {
  const updated = normalized.replace(searchBlock, replaceBlock);
  fs.writeFileSync(path, updated.replace(/\n/g, '\r\n'), 'utf8');
  console.log('Successfully updated home_screen.dart!');
} else {
  console.log('searchBlock not found!');
}
