import { describe, expect, it } from 'vitest';

describe('Step 41 — FixKaro Multi-City Service Area Management Subsystem', () => {
  const mockServiceAreas = [
    { pincode: '110070', areaName: 'Vasant Kunj', cityName: 'Delhi', isEnabled: true },
    { pincode: '122002', areaName: 'DLF Cyber City', cityName: 'Gurugram', isEnabled: true },
    { pincode: '201301', areaName: 'Sector 62', cityName: 'Noida', isEnabled: false }, // Disabled area
  ];

  function checkPincodeCoverage(pincode: string) {
    const area = mockServiceAreas.find(a => a.pincode === pincode);
    if (!area || !area.isEnabled) {
      return { isServed: false, message: 'FixKaro service is coming soon to your pincode!' };
    }
    return { isServed: true, areaName: area.areaName, cityName: area.cityName };
  }

  it('validates active PIN code coverage accurately', () => {
    const res1 = checkPincodeCoverage('110070');
    expect(res1.isServed).toBe(true);
    expect(res1.cityName).toBe('Delhi');

    const res2 = checkPincodeCoverage('122002');
    expect(res2.isServed).toBe(true);
    expect(res2.cityName).toBe('Gurugram');
  });

  it('returns Coming Soon state for unserved or disabled PIN codes', () => {
    const resUnserved = checkPincodeCoverage('500001'); // Hyderabad
    expect(resUnserved.isServed).toBe(false);
    expect(resUnserved.message).toContain('coming soon');

    const resDisabled = checkPincodeCoverage('201301'); // Disabled Noida area
    expect(resDisabled.isServed).toBe(false);
  });
});
