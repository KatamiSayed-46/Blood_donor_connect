const fs = require('fs');
const path = require('path');

// Feature flags: modules.json, overridable with MODULES_OFF=chat,squads
function loadFlags() {
  const flags = JSON.parse(fs.readFileSync(path.join(__dirname, '../../modules.json'), 'utf8'));
  (process.env.MODULES_OFF || '')
    .split(',')
    .map((s) => s.trim())
    .filter(Boolean)
    .forEach((k) => (flags[k] = false));
  return flags;
}

module.exports = { loadFlags };
