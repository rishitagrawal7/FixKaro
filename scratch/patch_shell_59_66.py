import os

shell_path = r"c:\FixKaro\fixkaro_app\lib\features\admin\presentation\admin_shell.dart"

with open(shell_path, 'r', encoding='utf-8') as f:
    content = f.read()

imports_59_66 = '''import 'admin_contracts_view.dart';
import 'admin_developer_portal_view.dart';
import 'admin_localization_view.dart';
import 'admin_referrals_growth_view.dart';
import 'admin_amc_subscriptions_view.dart';
import 'admin_marketplace_intelligence_view.dart';
import 'admin_trust_verification_view.dart';
import 'admin_release_governance_view.dart';
'''

enum_59_66 = '''  contracts,
  developerPortal,
  localization,
  referralsGrowth,
  amcSubscriptions,
  marketplaceIntelligence,
  trustVerification,
  releaseGovernance,
'''

switch_59_66 = '''      case AdminNavSection.contracts:
        return const AdminContractsView();
      case AdminNavSection.developerPortal:
        return const AdminDeveloperPortalView();
      case AdminNavSection.localization:
        return const AdminLocalizationView();
      case AdminNavSection.referralsGrowth:
        return const AdminReferralsGrowthView();
      case AdminNavSection.amcSubscriptions:
        return const AdminAmcSubscriptionsView();
      case AdminNavSection.marketplaceIntelligence:
        return const AdminMarketplaceIntelligenceView();
      case AdminNavSection.trustVerification:
        return const AdminTrustVerificationView();
      case AdminNavSection.releaseGovernance:
        return const AdminReleaseGovernanceView();
'''

nav_items_59_66 = '''    _NavItem(
      icon: Icons.description_rounded,
      label: 'Legal Contracts',
      section: AdminNavSection.contracts,
      category: 'Governance & Ops',
    ),
    _NavItem(
      icon: Icons.code_rounded,
      label: 'Developer Portal',
      section: AdminNavSection.developerPortal,
      category: 'Governance & Ops',
    ),
    _NavItem(
      icon: Icons.translate_rounded,
      label: 'Localization Center',
      section: AdminNavSection.localization,
      category: 'Governance & Ops',
    ),
    _NavItem(
      icon: Icons.card_giftcard_rounded,
      label: 'Referrals Engine',
      section: AdminNavSection.referralsGrowth,
      category: 'Governance & Ops',
    ),
    _NavItem(
      icon: Icons.auto_awesome_motion_rounded,
      label: 'AMC & Subscriptions',
      section: AdminNavSection.amcSubscriptions,
      category: 'Governance & Ops',
    ),
    _NavItem(
      icon: Icons.map_rounded,
      label: 'Marketplace Intelligence',
      section: AdminNavSection.marketplaceIntelligence,
      category: 'Governance & Ops',
    ),
    _NavItem(
      icon: Icons.verified_user_rounded,
      label: 'Platform Trust Center',
      section: AdminNavSection.trustVerification,
      category: 'Governance & Ops',
    ),
    _NavItem(
      icon: Icons.rocket_launch_rounded,
      label: 'Release Governance',
      section: AdminNavSection.releaseGovernance,
      category: 'Governance & Ops',
    ),
'''

if 'AdminContractsView' not in content:
    # Add imports at top
    content = imports_59_66 + content

    # Add enum values before closing brace of AdminNavSection
    enum_idx = content.find('enum AdminNavSection {')
    enum_end_idx = content.find('}', enum_idx)
    content = content[:enum_end_idx] + enum_59_66 + content[enum_end_idx:]

    # Add switch cases inside _buildBody
    switch_idx = content.find('switch (_selectedSection) {')
    switch_body_idx = content.find('default:', switch_idx)
    content = content[:switch_body_idx] + switch_59_66 + content[switch_body_idx:]

    # Add nav items into _items list
    items_idx = content.find('final List<_NavItem> _items =')
    items_end_idx = content.find('];', items_idx)
    content = content[:items_end_idx] + nav_items_59_66 + content[items_end_idx:]

    with open(shell_path, 'w', encoding='utf-8') as f:
        f.write(content)
    print("Successfully patched admin_shell.dart for Index 59-66!")
else:
    print("admin_shell.dart already contains Index 59-66 entries.")
