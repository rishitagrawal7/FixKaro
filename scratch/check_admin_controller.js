const fs = require('fs');
const content = fs.readFileSync('backend/src/controllers/admin.controller.ts', 'utf8');
const lines = content.split('\n');
lines.forEach((l, i) => {
  if (l.includes('request.user?.role !==')) {
    console.log(i + 1, l.trim());
  }
});
