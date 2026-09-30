import os
import glob

views = glob.glob(r"c:\FixKaro\fixkaro_app\lib\features\admin\presentation\admin_*.dart")

for view in views:
    with open(view, 'r', encoding='utf-8') as f:
        lines = f.readlines()
    
    new_lines = [l for l in lines if "fixkaro_design_system.dart" not in l]
    
    if len(new_lines) != len(lines):
        with open(view, 'w', encoding='utf-8') as f:
            f.writelines(new_lines)
        print(f"Cleaned {os.path.basename(view)}")

# Also clean unused import in admin_shell.dart if any
with open(r"c:\FixKaro\fixkaro_app\lib\features\admin\presentation\admin_shell.dart", 'r', encoding='utf-8') as f:
    shell_lines = f.readlines()

new_shell_lines = [l for l in shell_lines if "import 'admin_incident_response_view.dart';" not in l or shell_lines.count(l) == 1]
with open(r"c:\FixKaro\fixkaro_app\lib\features\admin\presentation\admin_shell.dart", 'w', encoding='utf-8') as f:
    f.writelines(new_shell_lines)
