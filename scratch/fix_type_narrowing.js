const fs = require('fs');
let content = fs.readFileSync('backend/src/controllers/admin.controller.ts', 'utf8');

const target = "if (!['ADMIN', 'STAFF', 'OPS', 'FINANCE'].includes(request.user?.role || ''))";
const replacement = "if (!request.user || !['ADMIN', 'STAFF', 'OPS', 'FINANCE'].includes(request.user.role))";

content = content.replaceAll(target, replacement);
fs.writeFileSync('backend/src/controllers/admin.controller.ts', content, 'utf8');
console.log('Updated admin.controller.ts type narrowing');
