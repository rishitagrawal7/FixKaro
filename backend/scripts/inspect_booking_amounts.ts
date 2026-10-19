import { PrismaClient } from '@prisma/client';

const prisma = new PrismaClient();

async function main() {
  const b = await prisma.booking.findFirst({
    select: {
      id: true,
      bookingReference: true,
      totalPaise: true,
      subtotalPaise: true,
      scheduledStartTime: true,
      status: true
    }
  });
  console.log('Sample booking record from DB:');
  console.log({
    id: b?.id,
    bookingReference: b?.bookingReference,
    totalPaise: b?.totalPaise?.toString(),
    subtotalPaise: b?.subtotalPaise?.toString(),
    scheduledStartTime: b?.scheduledStartTime,
    status: b?.status
  });

  const countWithTotal = await prisma.booking.count({ where: { totalPaise: { gt: 0 } } });
  const countWithZero = await prisma.booking.count({ where: { totalPaise: 0 } });
  console.log(`Total bookings with totalPaise > 0: ${countWithTotal}`);
  console.log(`Total bookings with totalPaise == 0: ${countWithZero}`);

  await prisma.$disconnect();
}

main().catch(err => {
  console.error(err);
  process.exit(1);
});
