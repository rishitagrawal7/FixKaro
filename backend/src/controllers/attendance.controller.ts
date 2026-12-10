import { FastifyRequest, FastifyReply } from 'fastify';
import { PrismaClient } from '@prisma/client';

let prismaClient: PrismaClient | null = null;

export function setAttendancePrismaClient(client: PrismaClient) {
  prismaClient = client;
}

function getPrisma(): PrismaClient {
  if (!prismaClient) throw new Error('Prisma client not initialized for AttendanceController');
  return prismaClient;
}

export async function workerCheckInHandler(request: FastifyRequest, reply: FastifyReply) {
  const prisma = getPrisma() as any;
  const workerUserId = request.user!.userId;
  const todayDate = new Date().toISOString().split('T')[0];

  const existing = await prisma.workerAttendance.findUnique({
    where: { workerId_date: { workerId: workerUserId, date: todayDate } }
  });

  if (existing && existing.checkInTime) {
    return reply.status(400).send({
      success: false,
      error: { code: 'DUPLICATE_CHECK_IN', message: 'You have already checked in for today.', requestId: request.id }
    });
  }

  const attendance = existing
    ? await prisma.workerAttendance.update({
        where: { id: existing.id },
        data: { checkInTime: new Date(), status: 'PRESENT' }
      })
    : await prisma.workerAttendance.create({
        data: { workerId: workerUserId, date: todayDate, checkInTime: new Date(), status: 'PRESENT' }
      });

  return reply.status(200).send({ success: true, message: 'Checked in successfully.', data: attendance });
}

export async function workerCheckOutHandler(request: FastifyRequest, reply: FastifyReply) {
  const prisma = getPrisma() as any;
  const workerUserId = request.user!.userId;
  const todayDate = new Date().toISOString().split('T')[0];

  const existing = await prisma.workerAttendance.findUnique({
    where: { workerId_date: { workerId: workerUserId, date: todayDate } }
  });

  if (!existing || !existing.checkInTime) {
    return reply.status(400).send({
      success: false,
      error: { code: 'CHECK_IN_REQUIRED', message: 'You must check in before checking out.', requestId: request.id }
    });
  }

  if (existing.checkOutTime) {
    return reply.status(400).send({
      success: false,
      error: { code: 'DUPLICATE_CHECK_OUT', message: 'You have already checked out for today.', requestId: request.id }
    });
  }

  const attendance = await prisma.workerAttendance.update({
    where: { id: existing.id },
    data: { checkOutTime: new Date() }
  });

  return reply.status(200).send({ success: true, message: 'Checked out successfully.', data: attendance });
}

export async function getTodayAttendanceHandler(request: FastifyRequest, reply: FastifyReply) {
  const prisma = getPrisma() as any;
  const workerUserId = request.user!.userId;
  const todayDate = new Date().toISOString().split('T')[0];

  const attendance = await prisma.workerAttendance.findUnique({
    where: { workerId_date: { workerId: workerUserId, date: todayDate } },
    include: { shift: true }
  });

  return reply.status(200).send({
    success: true,
    data: attendance || { workerId: workerUserId, date: todayDate, status: 'NOT_CHECKED_IN' }
  });
}

export async function getAdminAttendanceHandler(request: FastifyRequest, reply: FastifyReply) {
  const prisma = getPrisma() as any;
  const { date, status } = request.query as { date?: string; status?: string };

  const where: any = {};
  if (date) where.date = date;
  if (status) where.status = status;

  const records = await prisma.workerAttendance.findMany({
    where,
    include: { shift: true },
    orderBy: { createdAt: 'desc' },
    take: 100,
  });

  return reply.status(200).send({ success: true, data: records });
}

export async function createShiftHandler(request: FastifyRequest, reply: FastifyReply) {
  const prisma = getPrisma() as any;
  const { name, startTime, endTime, operatingDays } = (request.body as any) || {};

  if (!name || !startTime || !endTime) {
    return reply.status(400).send({
      success: false,
      error: { code: 'INVALID_INPUT', message: 'name, startTime, and endTime are required.', requestId: request.id }
    });
  }

  const shift = await prisma.shiftDefinition.create({
    data: { name, startTime, endTime, operatingDays: operatingDays || 'MON,TUE,WED,THU,FRI,SAT' }
  });

  return reply.status(201).send({ success: true, data: shift });
}

export async function getShiftsHandler(request: FastifyRequest, reply: FastifyReply) {
  const prisma = getPrisma() as any;
  const shifts = await prisma.shiftDefinition.findMany({ where: { isActive: true }, orderBy: { name: 'asc' } });
  return reply.status(200).send({ success: true, data: shifts });
}
