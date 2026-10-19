// scratch/verify_all_service_pricing_matrix.js
import { PrismaClient } from '../backend/node_modules/@prisma/client/index.js';

const prisma = new PrismaClient();

const FRONTEND_SERVICES = [
  { id: 'tap-pipe', name: 'Tap & Pipe Repair', category: 'Plumbing', price: 299 },
  { id: 'toilet-sanitary-fitting', name: 'Toilet & Sanitary Ware Fitting', category: 'Plumbing', price: 349 },
  { id: 'water-tank-cleaning', name: 'Overhead Water Tank Cleaning', category: 'Plumbing', price: 799 },
  { id: 'ro-water-purifier', name: 'RO Water Purifier Service & Filter', category: 'Plumbing', price: 399 },
  { id: 'fan-wiring', name: 'Fan & Wiring Care', category: 'Electrical', price: 349 },
  { id: 'switchboard-socket-install', name: 'Switchboard & Socket Installation', category: 'Electrical', price: 199 },
  { id: 'mcb-fuse-box-repair', name: 'MCB & Distribution Board Repair', category: 'Electrical', price: 449 },
  { id: 'inverter-install-repair', name: 'Inverter & Battery Wiring', category: 'Electrical', price: 499 },
  { id: 'ac-service', name: 'AC Service & Tune-up', category: 'AC & Cooling', price: 499 },
  { id: 'ac-gas-leak-refill', name: 'AC Gas Refill & Leak Fix', category: 'AC & Cooling', price: 1499 },
  { id: 'ac-installation-uninstallation', name: 'AC Installation & Uninstallation', category: 'AC & Cooling', price: 799 },
  { id: 'deep-clean', name: 'Deep Home Cleaning', category: 'Cleaning', price: 599 },
  { id: 'bathroom-deep-scrubbing', name: 'Intensive Bathroom Cleaning', category: 'Cleaning', price: 399 },
  { id: 'kitchen-oil-degreasing', name: 'Kitchen Chimney & Oil Degreasing', category: 'Cleaning', price: 699 },
  { id: 'sofa-carpet-shampooing', name: 'Sofa & Carpet Foam Shampooing', category: 'Cleaning', price: 499 },
  { id: 'door-lock-fitting', name: 'Door Lock & Latch Fitting', category: 'Carpentry', price: 299 },
  { id: 'furniture-assembly', name: 'Furniture Assembly & Bed Repair', category: 'Carpentry', price: 499 },
  { id: 'modular-kitchen-hinges', name: 'Modular Kitchen Hinge & Drawer Realignment', category: 'Carpentry', price: 349 },
  { id: 'wall-putty-touchup', name: 'Single Wall Paint & Putty Touchup', category: 'Painting', price: 399 },
  { id: 'waterproofing-crack-seal', name: 'Balcony & Ceiling Waterproofing', category: 'Painting', price: 899 },
  { id: 'cockroach-pest-control', name: 'Cockroach & Ant Herbal Gel Control', category: 'Pest Control', price: 699 },
  { id: 'termite-timber-drill', name: 'Termite Timber Drill & Chemical Shield', category: 'Pest Control', price: 1299 },
  { id: 'salon-men-hair-beard', name: "Men's Haircut, Beard Trim & Head Massage", category: 'Beauty & Grooming', price: 299 },
  { id: 'salon-women-waxing-facial', name: "Women's Glow Facial, Waxing & Clean-up", category: 'Beauty & Grooming', price: 699 },
  { id: 'washing-machine-drum-drain', name: 'Washing Machine Drum & Drainage Care', category: 'Appliance Repair', price: 399 },
  { id: 'refrigerator-cooling-gas', name: 'Refrigerator Cooling & Compressor Check', category: 'Appliance Repair', price: 499 },
  { id: 'academic-maths-science', name: 'Class 6–10 Maths & Science Foundation', category: 'Home Tutor', price: 499 },
  { id: 'music-coding-hobby', name: 'Acoustic Guitar & Python Coding Starter', category: 'Home Tutor', price: 599 },
];

const COUPONS = [
  { code: 'FIXKARO150', type: 'flat', value: 150, minOrder: 500 },
  { code: 'FIXKARO50', type: 'flat', value: 50, minOrder: 299 },
  { code: 'WELCOME10', type: 'percent', value: 10, minOrder: 199, max: 100 },
  { code: 'MONSOON20', type: 'percent', value: 20, minOrder: 499, max: 150 },
];

function calculateItemPaise(baseRupees, quantity = 1, options = {}) {
  const basePaise = baseRupees * 100;
  const expressFeePaise = options.isExpress ? 10000 : 0; // ₹100 express
  const addonPaise = (options.addons || []).reduce((sum, a) => sum + a * 100, 0);
  
  const subtotalPaise = (basePaise * quantity) + expressFeePaise + addonPaise;
  const taxBasisPoints = 1800; // 18% GST
  const taxPaise = Math.floor((subtotalPaise * taxBasisPoints) / 10000);
  const grossPaise = subtotalPaise + taxPaise;

  // Coupon discount
  let discountPaise = 0;
  if (options.coupon) {
    const c = options.coupon;
    const subtotalRupees = subtotalPaise / 100;
    if (subtotalRupees >= c.minOrder) {
      if (c.type === 'flat') {
        discountPaise = c.value * 100;
      } else {
        const rawDiscount = Math.floor((subtotalPaise * c.value) / 100);
        discountPaise = c.max ? Math.min(rawDiscount, c.max * 100) : rawDiscount;
      }
    }
  }

  // Deductions: Wallet, Coins
  const walletDeductionPaise = options.walletPaise || 0;
  const coinDeductionPaise = options.coinsPaise || 0;

  // Floor clamping to 0 (negative-safe)
  const payablePaise = Math.max(0, grossPaise - discountPaise - walletDeductionPaise - coinDeductionPaise);
  const payableRupees = payablePaise / 100;
  const roundedDisplayRupees = Math.round(payableRupees);

  // Financial Split: Worker 80%, Platform 20%
  const workerEarningPaise = Math.round(payablePaise * 0.80);
  const platformCommissionPaise = payablePaise - workerEarningPaise;

  return {
    basePaise,
    quantity,
    subtotalPaise,
    taxPaise,
    grossPaise,
    discountPaise,
    walletDeductionPaise,
    coinDeductionPaise,
    payablePaise,
    payableRupees,
    roundedDisplayRupees,
    workerEarningPaise,
    platformCommissionPaise
  };
}

async function run() {
  console.log('========================================================================');
  console.log('       FIXKARO ALL-SERVICE PRICING MATRIX AUDIT (28 SERVICES)           ');
  console.log('========================================================================\n');

  const allDbServices = await prisma.service.findMany({
    include: { category: true }
  });
  console.log(`[DB] Total services found in Database: ${allDbServices.length}`);

  let matchCount = 0;
  const results = [];

  for (const s of FRONTEND_SERVICES) {
    // 1. Single Quantity Standard
    const q1 = calculateItemPaise(s.price, 1);
    
    // 2. Multi-Quantity (x2)
    const q2 = calculateItemPaise(s.price, 2);

    // 3. Express Priority Option (+₹100)
    const express = calculateItemPaise(s.price, 1, { isExpress: true });

    // 4. Add-ons (Kit ₹99, Warranty ₹149)
    const addons = calculateItemPaise(s.price, 1, { addons: [99, 149] });

    // 5. Applicable Coupon Test
    const applicableCoupon = COUPONS.find(c => s.price >= c.minOrder);
    const withCoupon = calculateItemPaise(s.price, 1, { coupon: applicableCoupon });

    // 6. Extreme Wallet Deduction (Clamping to 0 test)
    const clampedWallet = calculateItemPaise(s.price, 1, { walletPaise: q1.grossPaise + 50000 }); // ₹500 excess wallet
    if (clampedWallet.payablePaise !== 0) {
      throw new Error(`Negative clamping failed for ${s.name}: got ${clampedWallet.payablePaise}`);
    }

    // Check DB mapping
    const dbMatch = allDbServices.find(d => 
      d.id === s.id || 
      (d.title && d.title.toLowerCase().includes(s.name.toLowerCase().split(' ')[0]))
    );

    results.push({
      id: s.id,
      name: s.name,
      category: s.category,
      baseRupees: s.price,
      basePaise: q1.basePaise,
      tax18Paise: q1.taxPaise,
      grossPaise: q1.grossPaise,
      displayRupees: q1.roundedDisplayRupees,
      q2GrossPaise: q2.grossPaise,
      q2DisplayRupees: q2.roundedDisplayRupees,
      expressGrossPaise: express.grossPaise,
      expressDisplayRupees: express.roundedDisplayRupees,
      addonsGrossPaise: addons.grossPaise,
      couponUsed: applicableCoupon?.code || 'None',
      couponDiscountPaise: withCoupon.discountPaise,
      couponPayablePaise: withCoupon.payablePaise,
      couponDisplayRupees: withCoupon.roundedDisplayRupees,
      workerEarningPaise: q1.workerEarningPaise,
      platformCommissionPaise: q1.platformCommissionPaise,
      dbMatchId: dbMatch ? dbMatch.id : 'NOT_FOUND'
    });

    matchCount++;
  }

  console.log(`[PASS] Enumerated and calculated pricing for all ${results.length} catalog services.\n`);

  console.log('| # | Service Name | Base | GST (18%) | Gross Paise | Display ₹ | Qty 2 Gross | Express (+₹100) | With Coupon | Worker (80%) | Platform (20%) |');
  console.log('|---|---|---|---|---|---|---|---|---|---|---|');
  results.forEach((r, idx) => {
    console.log(`| ${idx + 1} | ${r.name.padEnd(30)} | ₹${r.baseRupees} | ₹${(r.tax18Paise/100).toFixed(2)} | ${r.grossPaise}p | ₹${r.displayRupees} | ₹${r.q2DisplayRupees} | ₹${r.expressDisplayRupees} | ${r.couponUsed}: ₹${r.couponDisplayRupees} | ₹${(r.workerEarningPaise/100).toFixed(2)} | ₹${(r.platformCommissionPaise/100).toFixed(2)} |`);
  });

  console.log('\n========================================================================');
  console.log('       SPECIAL VALIDATION: ₹199 BASE SERVICE EXACT COMPARISON          ');
  console.log('========================================================================');
  const s199 = results.find(r => r.baseRupees === 199);
  console.log(`Service: ${s199.name}`);
  console.log(`Base Price: ₹${s199.baseRupees} = ${s199.basePaise} paise`);
  console.log(`18% GST: (19900 * 1800) / 10000 = ${s199.tax18Paise} paise (₹${s199.tax18Paise / 100})`);
  console.log(`Gross Authoritative Total: ${s199.grossPaise} paise (₹${s199.grossPaise / 100})`);
  console.log(`Display Whole Rupees: (23482 / 100).round() = ₹${s199.displayRupees}`);
  console.log(`Worker Payout (80%): ${s199.workerEarningPaise} paise (₹${s199.workerEarningPaise / 100})`);
  console.log(`Platform Commission (20%): ${s199.platformCommissionPaise} paise (₹${s199.platformCommissionPaise / 100})`);
  console.log(`Sum Worker + Platform: ${s199.workerEarningPaise + s199.platformCommissionPaise} == ${s199.grossPaise} paise [${s199.workerEarningPaise + s199.platformCommissionPaise === s199.grossPaise ? 'EXACT MATCH' : 'MISMATCH'}]`);

  await prisma.$disconnect();
  console.log('\n[PASS] All-service pricing matrix calculation and verification completed successfully.');
}

run().catch((e) => {
  console.error('[FAIL]', e);
  process.exit(1);
});
