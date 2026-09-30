import os

# 1. Fix admin_ai_copilot_view.dart
copilot_path = r"c:\FixKaro\fixkaro_app\lib\features\admin\presentation\admin_ai_copilot_view.dart"
with open(copilot_path, "r", encoding="utf-8") as f:
    copilot_content = f.read()

copilot_content = copilot_content.replace(
    "'Summarize today's important Admin alerts.'",
    '"Summarize today\'s important Admin alerts."'
)

with open(copilot_path, "w", encoding="utf-8") as f:
    f.write(copilot_content)

# 2. Fix admin_tax_reconciliation_view.dart
tax_path = r"c:\FixKaro\fixkaro_app\lib\features\admin\presentation\admin_tax_reconciliation_view.dart"
with open(tax_path, "r", encoding="utf-8") as f:
    tax_content = f.read()

if "'''" in tax_content:
    tax_content = tax_content.split("'''")[0]

with open(tax_path, "w", encoding="utf-8") as f:
    f.write(tax_content.strip() + "\n")

# 3. Fix admin_shell.dart
shell_path = r"c:\FixKaro\fixkaro_app\lib\features\admin\presentation\admin_shell.dart"
with open(shell_path, "r", encoding="utf-8") as f:
    shell_content = f.read()

# Fix case AdminNavSection.taxReconciliation inside _buildSectionContent
shell_content = shell_content.replace(
    "case AdminNavSection.taxReconciliation:\n        return 'Tax & GST Compliance';",
    "case AdminNavSection.taxReconciliation:\n        return const AdminTaxReconciliationView();"
)

with open(shell_path, "w", encoding="utf-8") as f:
    f.write(shell_content)

print("Fixed syntax in all 3 files!")
