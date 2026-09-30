import os

shell_path = r"c:\FixKaro\fixkaro_app\lib\features\admin\presentation\admin_shell.dart"
with open(shell_path, "r", encoding="utf-8") as f:
    content = f.read()

# 1. Add import
if "import 'admin_tax_reconciliation_view.dart';" not in content:
    content = "import 'admin_tax_reconciliation_view.dart';\n" + content

# 2. Add enum value
if "taxReconciliation," not in content:
    content = content.replace("  releaseGovernance,\n}", "  releaseGovernance,\n  taxReconciliation,\n}")

# 3. Add to _buildSectionContent
case_code = '''      case AdminNavSection.taxReconciliation:
        return const AdminTaxReconciliationView();
      case AdminNavSection.releaseGovernance:'''

if "case AdminNavSection.taxReconciliation:" not in content:
    content = content.replace("      case AdminNavSection.releaseGovernance:", case_code)

# 4. Add to navigation items list
nav_item_code = '''          _buildNavItem(AdminNavSection.taxReconciliation, 'Tax & GST Compliance', Icons.receipt_long),
          _buildNavItem(AdminNavSection.releaseGovernance, 'Release Governance', Icons.rocket_launch),'''

if "_buildNavItem(AdminNavSection.taxReconciliation" not in content:
    content = content.replace("          _buildNavItem(AdminNavSection.releaseGovernance, 'Release Governance', Icons.rocket_launch),", nav_item_code)

with open(shell_path, "w", encoding="utf-8") as f:
    f.write(content)

print("Updated admin_shell.dart with Tax & GST Compliance section!")
