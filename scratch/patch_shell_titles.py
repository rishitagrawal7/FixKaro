import os

shell_path = r"c:\FixKaro\fixkaro_app\lib\features\admin\presentation\admin_shell.dart"

with open(shell_path, 'r', encoding='utf-8') as f:
    content = f.read()

group_cases = '''      case AdminNavSection.contracts:
      case AdminNavSection.developerPortal:
      case AdminNavSection.localization:
      case AdminNavSection.referralsGrowth:
      case AdminNavSection.amcSubscriptions:
      case AdminNavSection.marketplaceIntelligence:
      case AdminNavSection.trustVerification:
      case AdminNavSection.releaseGovernance:
        return 'Governance & Advanced Ops';
'''

title_cases = '''      case AdminNavSection.contracts:
        return 'Contract & Legal Agreement Management';
      case AdminNavSection.developerPortal:
        return 'Developer & API Partner Portal';
      case AdminNavSection.localization:
        return 'Platform Accessibility & Localization Center';
      case AdminNavSection.referralsGrowth:
        return 'Customer Referral & Growth Engine';
      case AdminNavSection.amcSubscriptions:
        return 'Service Subscription & AMC Management';
      case AdminNavSection.marketplaceIntelligence:
        return 'Marketplace Demand & Supply Intelligence';
      case AdminNavSection.trustVerification:
        return 'Platform Trust & Verification Center';
      case AdminNavSection.releaseGovernance:
        return 'Release & Deployment Governance Center';
'''

if 'AdminNavSection.contracts:' not in content:
    # Insert group cases before `case AdminNavSection.aiCopilot:` in `_getSectionGroup`
    idx_group = content.find('case AdminNavSection.aiCopilot:')
    content = content[:idx_group] + group_cases + content[idx_group:]

    # Insert title cases before `case AdminNavSection.aiCopilot:` in `_getSectionTitle`
    idx_title = content.find('case AdminNavSection.aiCopilot:', content.find('String _getSectionTitle'))
    content = content[:idx_title] + title_cases + content[idx_title:]

    with open(shell_path, 'w', encoding='utf-8') as f:
        f.write(content)
    print("Patched section group and titles in admin_shell.dart!")
else:
    print("admin_shell.dart already has section groups and titles.")
