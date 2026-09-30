import glob

views = glob.glob(r"c:\FixKaro\fixkaro_app\lib\features\admin\presentation\*.dart")

for view in views:
    with open(view, 'r', encoding='utf-8') as f:
        content = f.read()
    
    if "FixKaroDesignSystem" in content and "fixkaro_design_system.dart" not in content:
        lines = content.splitlines(True)
        # Find first import line
        for i, line in enumerate(lines):
            if line.startswith("import "):
                lines.insert(i, "import '../../../core/design_system/fixkaro_design_system.dart';\n")
                break
        with open(view, 'w', encoding='utf-8') as f:
            f.writelines(lines)
        print(f"Restored import in {view}")
