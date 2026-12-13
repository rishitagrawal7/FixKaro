export interface AdminModuleFlagDef {
  key: string;
  label: string;
  category: string;
  description: string;
  defaultEnabled: boolean;
}

export const NON_CRITICAL_ADMIN_MODULE_FLAGS: AdminModuleFlagDef[] = [
  { key: 'admin_module_unsaved_tools', label: 'Admin: Unsaved tools', category: 'ADMIN_MODULE', description: 'Tools whose data is kept only in memory and lost on restart.', defaultEnabled: false },
  { key: 'admin_module_loyalty', label: 'Admin: Loyalty Center', category: 'ADMIN_MODULE', description: 'Non-pilot loyalty & rewards admin module.', defaultEnabled: false },
  { key: 'admin_module_referrals_growth', label: 'Admin: Referrals & Growth', category: 'ADMIN_MODULE', description: 'Non-pilot referrals & marketing attribution module.', defaultEnabled: false },
  { key: 'admin_module_inventory', label: 'Admin: Inventory & Assets', category: 'ADMIN_MODULE', description: 'Non-pilot inventory & worker equipment module.', defaultEnabled: false },
  { key: 'admin_module_warranty', label: 'Admin: Warranty & Claims', category: 'ADMIN_MODULE', description: 'Non-pilot warranty & damage claims admin module.', defaultEnabled: false },
  { key: 'admin_module_ai_copilot', label: 'Admin: AI Copilot', category: 'ADMIN_MODULE', description: 'Non-pilot AI copilot & executive KPI module.', defaultEnabled: false },
  { key: 'admin_module_enterprise_b2b', label: 'Admin: Enterprise B2B', category: 'ADMIN_MODULE', description: 'Non-pilot B2B, contracts & partner accounts module.', defaultEnabled: false },
  { key: 'admin_module_subscriptions', label: 'Admin: AMC & Subscriptions', category: 'ADMIN_MODULE', description: 'Non-pilot AMC & membership optimization module.', defaultEnabled: false },
  { key: 'admin_module_bi_forecasting', label: 'Admin: BI & Forecasting', category: 'ADMIN_MODULE', description: 'Non-pilot business intelligence & forecasting module.', defaultEnabled: false },
  { key: 'admin_module_data_pipeline', label: 'Admin: Data Pipeline', category: 'ADMIN_MODULE', description: 'Non-pilot data pipeline, import & migration module.', defaultEnabled: false },
  { key: 'admin_module_developer_portal', label: 'Admin: Developer Portal', category: 'ADMIN_MODULE', description: 'Non-pilot developer portal, webhooks & API rate limits.', defaultEnabled: false },
  { key: 'admin_module_infra_ops', label: 'Admin: Infra & Cache Ops', category: 'ADMIN_MODULE', description: 'Non-pilot cache/queue, DB perf & cloud cost module.', defaultEnabled: false },
  { key: 'admin_module_golive_runbooks', label: 'Admin: Go-Live Runbooks', category: 'ADMIN_MODULE', description: 'Non-pilot deployment & release validation runbooks.', defaultEnabled: false },
  { key: 'admin_module_growth_automation', label: 'Admin: Growth Automation', category: 'ADMIN_MODULE', description: 'Non-pilot CRM, churn & lifecycle automation module.', defaultEnabled: false },
  { key: 'admin_module_b16_advanced', label: 'Admin: B16 Advanced Control', category: 'ADMIN_MODULE', description: 'Non-pilot B16 CMS/SEO, device integrity & leakage module.', defaultEnabled: false },
  { key: 'admin_module_b17_extended', label: 'Admin: B17 Extended Control', category: 'ADMIN_MODULE', description: 'Non-pilot B17 extended app control module.', defaultEnabled: false },
  { key: 'admin_module_ops_advanced', label: 'Admin: Advanced Ops Modules', category: 'ADMIN_MODULE', description: 'Non-pilot postponed ops modules (steps 42-87).', defaultEnabled: false },
];

export interface AdminRouteFlagRule {
  prefix: string;
  flagKey: string;
}

export const ADMIN_ROUTE_FLAG_RULES: AdminRouteFlagRule[] = [
  { prefix: '/api/v1/admin/loyalty', flagKey: 'admin_module_loyalty' },
  { prefix: '/api/v1/admin/referrals', flagKey: 'admin_module_referrals_growth' },
  { prefix: '/api/v1/admin/inventory', flagKey: 'admin_module_inventory' },
  { prefix: '/api/v1/admin/warranty', flagKey: 'admin_module_warranty' },
  { prefix: '/api/v1/admin/ai-copilot', flagKey: 'admin_module_ai_copilot' },
  { prefix: '/api/v1/admin/enterprise-b2b', flagKey: 'admin_module_enterprise_b2b' },
  { prefix: '/api/v1/admin/subscriptions', flagKey: 'admin_module_subscriptions' },
  { prefix: '/api/v1/admin/bi', flagKey: 'admin_module_bi_forecasting' },
  { prefix: '/api/v1/admin/data-pipeline', flagKey: 'admin_module_data_pipeline' },
  { prefix: '/api/v1/admin/developer-portal', flagKey: 'admin_module_developer_portal' },
  { prefix: '/api/v1/admin/cache-queue', flagKey: 'admin_module_infra_ops' },
  { prefix: '/api/v1/admin/golive', flagKey: 'admin_module_golive_runbooks' },
  { prefix: '/api/v1/admin/growth-automation', flagKey: 'admin_module_growth_automation' },
  { prefix: '/api/v1/admin/b16/cms', flagKey: 'admin_module_b16_advanced' },
  { prefix: '/api/v1/admin/b16/device-integrity', flagKey: 'admin_module_b16_advanced' },
  { prefix: '/api/v1/admin/b16/leakage', flagKey: 'admin_module_b16_advanced' },
  { prefix: '/api/v1/admin/b17', flagKey: 'admin_module_b17_extended' },
  { prefix: '/api/v1/admin/ops-advanced', flagKey: 'admin_module_ops_advanced' },
];

export function matchAdminModuleFlag(url: string): AdminRouteFlagRule | null {
  const path = url.split('?')[0];
  for (const rule of ADMIN_ROUTE_FLAG_RULES) {
    if (path === rule.prefix || path.startsWith(`${rule.prefix}/`)) {
      return rule;
    }
  }
  return null;
}
