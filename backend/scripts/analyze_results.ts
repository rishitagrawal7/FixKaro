import fs from 'fs';

const data = JSON.parse(fs.readFileSync('autonomous_audit_report_complete.json', 'utf8'));

interface ApiIssue {
  route: string;
  section: string;
  label: string;
  apiCalls: string[];
}

const with4xx5xx: ApiIssue[] = [];
const with200: { route: string; label: string; apis: string[] }[] = [];
const uiOnly: { route: string; label: string }[] = [];
const routesWithZeroControls: string[] = [];

for (const r of data.routes) {
  if (r.controlsDiscovered === 0) {
    routesWithZeroControls.push(`${r.route} (#${r.section})`);
  }
  for (const c of r.controlsTested) {
    const calls: string[] = c.apiCalls || [];
    const has4xx = calls.some(a => a.includes('(4'));
    const has5xx = calls.some(a => a.includes('(5'));
    const has200 = calls.some(a => a.includes('(200)'));

    if (has4xx || has5xx) {
      with4xx5xx.push({ route: r.route, section: r.section, label: c.label, apiCalls: calls });
    } else if (has200) {
      with200.push({ route: r.route, label: c.label, apis: calls });
    } else {
      uiOnly.push({ route: r.route, label: c.label });
    }
  }
}

console.log('Total routes audited:', data.routes.length);
console.log('Total controls evaluated:', data.totalControls);
console.log('\n--- Controls with 4xx/5xx API responses (' + with4xx5xx.length + ') ---');
for (const item of with4xx5xx) {
  console.log(`[${item.route}] "${item.label}":`);
  item.apiCalls.forEach(c => console.log('   ->', c));
}

console.log('\n--- Controls with verified 200 OK API responses (' + with200.length + ') ---');
for (const item of with200.slice(0, 15)) {
  console.log(`[${item.route}] "${item.label}": ${item.apis.join(', ')}`);
}
if (with200.length > 15) console.log(`... and ${with200.length - 15} more verified API controls.`);

console.log('\n--- UI-Only Interactive Controls (' + uiOnly.length + ') ---');
console.log(`(Tab switches, dialog openers, form validation, filter toggles)`);

console.log('\n--- Routes with 0 Interactive Controls (' + routesWithZeroControls.length + ') ---');
console.log(routesWithZeroControls.join(', '));
