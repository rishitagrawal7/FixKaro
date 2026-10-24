const fs = require('fs');
let content = fs.readFileSync('backend/src/controllers/admin.controller.ts', 'utf8');

const target = "if (request.user?.role !== 'ADMIN' && request.user?.role !== 'STAFF')";
const replacement = "if (!['ADMIN', 'STAFF', 'OPS', 'FINANCE'].includes(request.user?.role || ''))";

const count = content.split(target).length - 1;
content = content.replaceAll(target, replacement);

fs.writeFileSync('backend/src/controllers/admin.controller.ts', content, 'utf8');
console.log(`Replaced ${count} occurrences in admin.controller.ts`);
