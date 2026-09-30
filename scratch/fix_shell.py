import os

shell_path = r"c:\FixKaro\fixkaro_app\lib\features\admin\presentation\admin_shell.dart"

with open(shell_path, 'r', encoding='utf-8') as f:
    lines = f.readlines()

# Truncate at line 936 where corruption started
clean_lines = lines[:935]

extra_code = '''      case AdminNavSection.contracts:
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
    }
  }
}
'''

with open(shell_path, 'w', encoding='utf-8') as f:
    f.writelines(clean_lines)
    f.write(extra_code)

print("Cleaned admin_shell.dart!")
