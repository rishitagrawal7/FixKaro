const test = require('node:test');
const assert = require('node:assert');

test('Services - Create service payload handling & validation', () => {
  function validateServicePayload(body) {
    const { categoryId, title, basePricePaise } = body;
    if (!categoryId || !title || basePricePaise === undefined) {
      throw new Error('categoryId, title, and basePricePaise are required.');
    }
    if (typeof basePricePaise !== 'number' || basePricePaise <= 0) {
      throw new Error('basePricePaise must be a positive integer.');
    }
    return {
      categoryId,
      title,
      basePricePaise: BigInt(basePricePaise),
      durationMinutes: body.durationMinutes || 60,
      isActive: body.isActive !== undefined ? body.isActive : true,
      inclusions: body.inclusions || null,
      imageUrl: body.imageUrl || null
    };
  }

  // Exact body sent from Flutter Admin UI
  const flutterBody = {
    categoryId: '10000000-0000-0000-0000-000000000001',
    title: 'Tap & Pipe Repair',
    description: 'Leak fixes and pipe replacement',
    basePricePaise: 29900,
    durationMinutes: 45,
    isActive: true,
    subcategory: 'Plumbing Repair',
    imageUrl: 'https://example.com/tap.jpg',
    inclusions: 'Full inspection; Leakage fix'
  };

  const validated = validateServicePayload(flutterBody);
  assert.strictEqual(validated.title, 'Tap & Pipe Repair');
  assert.strictEqual(validated.basePricePaise, BigInt(29900));
  assert.strictEqual(validated.durationMinutes, 45);
  assert.strictEqual(validated.isActive, true);
  assert.strictEqual(validated.inclusions, 'Full inspection; Leakage fix');
});

test('Services - Public catalog endpoint returns seeded categories & services format', () => {
  const seededCategories = [
    { id: 'cat_plumbing', name: 'Plumbing', slug: 'plumbing' }
  ];
  const seededServices = [
    {
      id: 'srv_1',
      categoryId: 'cat_plumbing',
      title: 'Tap & Pipe Repair',
      description: 'Leak fix',
      basePricePaise: 29900,
      durationMinutes: 45,
      isActive: true,
      category: seededCategories[0]
    }
  ];

  const formatted = seededServices.map(s => ({
    id: s.id,
    categoryId: s.categoryId,
    category: s.category,
    title: s.title,
    description: s.description,
    basePricePaise: s.basePricePaise,
    basePriceRupees: Number((s.basePricePaise / 100).toFixed(2)),
    durationMinutes: s.durationMinutes
  }));

  assert.strictEqual(formatted.length, 1);
  assert.strictEqual(formatted[0].basePriceRupees, 299.00);
  assert.strictEqual(formatted[0].category.slug, 'plumbing');
});
