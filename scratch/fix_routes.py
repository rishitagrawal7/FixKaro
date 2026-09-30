import os

routes_path = r"c:\FixKaro\fixkaro_app\backend\src\routes\admin.routes.ts"
with open(routes_path, "r", encoding="utf-8") as f:
    content = f.read()

# Remove the broken duplicate block around line 693
broken_block = """,
  // Index 57
  getAdminTaxDashboardHandler,
  getAdminTaxLedgerHandler,
  getAdminTaxReconciliationHandler,
  createAdminTaxAdjustmentHandler,
  getAdminTaxExceptionsHandler,
  updateAdminTaxExceptionStatusHandler,
  generateAdminTaxReportHandler
} from '../controllers/admin.controller';"""

content = content.replace(broken_block, "")

# Add Index 57 handler names into the main import block (right before getAdminContractsHandler)
import_insert = """  getAdminTaxDashboardHandler,
  getAdminTaxLedgerHandler,
  getAdminTaxReconciliationHandler,
  createAdminTaxAdjustmentHandler,
  getAdminTaxExceptionsHandler,
  updateAdminTaxExceptionStatusHandler,
  generateAdminTaxReportHandler,

  getAdminContractsHandler,"""

content = content.replace("  getAdminContractsHandler,", import_insert)

with open(routes_path, "w", encoding="utf-8") as f:
    f.write(content)

print("Fixed admin.routes.ts!")
