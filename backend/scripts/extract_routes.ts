import fs from 'fs';
import path from 'path';

const filePath = path.resolve('../lib/features/admin/presentation/admin_shell.dart');
const content = fs.readFileSync(filePath, 'utf8');

const regex = /_buildNavItem\(\s*AdminNavSection\.(\w+),\s*'([^']+)'/g;
const items: { section: string; title: string }[] = [];
let match;
while ((match = regex.exec(content)) !== null) {
  items.push({ section: match[1], title: match[2] });
}

console.log('Total routes found:', items.length);
fs.writeFileSync('admin_routes_list.json', JSON.stringify(items, null, 2));
console.log('Saved to admin_routes_list.json');
