import os

shell_path = r"c:\FixKaro\fixkaro_app\lib\features\admin\presentation\admin_shell.dart"
with open(shell_path, "r", encoding="utf-8") as f:
    content = f.read()

# Fix _getSectionGroup case for taxReconciliation
content = content.replace(
    "case AdminNavSection.taxReconciliation:\n        return const AdminTaxReconciliationView();",
    "case AdminNavSection.taxReconciliation:\n        return 'FINANCE & AUDIT';"
)

# Fix _getSectionTitle case for taxReconciliation
content = content.replace(
    "case AdminNavSection.taxReconciliation:\n        return const AdminTaxReconciliationView();",
    "case AdminNavSection.taxReconciliation:\n        return 'Tax & GST Compliance';"
)

# Clean duplicate import of admin_incident_response_view.dart if present
lines = content.split('\n')
seen_imports = set()
new_lines = []
for line in lines:
    if line.startswith("import 'admin_incident_response_view.dart';"):
        if line in seen_imports:
            continue
        seen_imports.add(line)
    new_lines.append(line)

content = '\n'.join(new_lines)

with open(shell_path, "w", encoding="utf-8") as f:
    f.write(content)

print("Fixed admin_shell.dart!")
