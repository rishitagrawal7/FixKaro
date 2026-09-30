import { FastifyInstance } from 'fastify';
import { requireAuth, requireRole } from '../middleware/auth.middleware.js';
import {
  workerCheckInHandler,
  workerCheckOutHandler,
  getTodayAttendanceHandler,
  getAdminAttendanceHandler,
  createShiftHandler,
  getShiftsHandler,
} from '../controllers/attendance.controller.js';

export async function attendanceRoutes(fastify: FastifyInstance) {
  fastify.post('/api/v1/worker/attendance/check-in', { preHandler: [requireAuth, requireRole('WORKER')] }, workerCheckInHandler);
  fastify.post('/api/v1/worker/attendance/check-out', { preHandler: [requireAuth, requireRole('WORKER')] }, workerCheckOutHandler);
  fastify.get('/api/v1/worker/attendance/today', { preHandler: [requireAuth, requireRole('WORKER')] }, getTodayAttendanceHandler);

  fastify.get('/api/v1/admin/attendance', { preHandler: [requireAuth, requireRole('ADMIN', 'STAFF')] }, getAdminAttendanceHandler);
  fastify.get('/api/v1/admin/attendance/shifts', { preHandler: [requireAuth, requireRole('ADMIN', 'STAFF')] }, getShiftsHandler);
  fastify.post('/api/v1/admin/attendance/shifts', { preHandler: [requireAuth, requireRole('ADMIN', 'STAFF')] }, createShiftHandler);
}
