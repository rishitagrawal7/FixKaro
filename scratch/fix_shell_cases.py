import os

shell_path = r"c:\FixKaro\fixkaro_app\lib\features\admin\presentation\admin_shell.dart"
with open(shell_path, "r", encoding="utf-8") as f:
    content = f.read()

# Replace lines in _buildSectionContent
old_block = """      case AdminNavSection.incidentResponse:
      case AdminNavSection.contracts:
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
      case AdminNavSection.taxReconciliation:
        return 'FINANCE & AUDIT';"""

new_block = """      case AdminNavSection.incidentResponse:
        return const AdminIncidentResponseView();
      case AdminNavSection.contracts:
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
      case AdminNavSection.taxReconciliation:
        return const AdminTaxReconciliationView();"""

content = content.replace(old_block, new_block)

# Clean up duplicate unused imports if present
lines = content.split('\n')
seen_imports = set()
clean_lines = []
for line in lines:
    if line.startswith("import 'admin_tax_reconciliation_view.dart';") or line.startswith("import 'admin_incident_response_view.dart';"):
        if line in seen_imports:
            continue
        seen_imports.add(line)
    clean_lines.append(line)

content = '\n'.join(clean_lines)

with open(shell_path, "w", encoding="utf-8") as f:
    f.write(content)

print("Fixed admin_shell.dart section cases!")
