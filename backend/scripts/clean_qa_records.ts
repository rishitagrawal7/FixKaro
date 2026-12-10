import { PrismaClient } from '@prisma/client';

const prisma = new PrismaClient();

async function main() {
  const r1 = await prisma.platformRuleDefinition.deleteMany({
    where: {
      OR: [
        { ruleName: { contains: 'Audit' } },
        { ruleId: { startsWith: 'APR-1792' } },
        { ruleId: { startsWith: 'RULE_AUDIT' } }
      ]
    }
  });
  console.log(`Successfully cleaned ${r1.count} disposable QA audit records.`);
  await prisma.$disconnect();
}

main().catch(err => {
  console.error(err);
  process.exit(1);
});
