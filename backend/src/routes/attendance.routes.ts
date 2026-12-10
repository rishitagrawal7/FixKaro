import { FastifyInstance } from 'fastify';
import { requireAuth, requireRole, requirePermission } from '../middleware/auth.middleware.js';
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

  fastify.get('/api/v1/admin/attendance', { preHandler: [requireAuth, requireRole('ADMIN', 'STAFF'), requirePermission('workers:view')] }, getAdminAttendanceHandler);
  fastify.get('/api/v1/admin/attendance/shifts', { preHandler: [requireAuth, requireRole('ADMIN', 'STAFF'), requirePermission('workers:view')] }, getShiftsHandler);
  fastify.post('/api/v1/admin/attendance/shifts', { preHandler: [requireAuth, requireRole('ADMIN', 'STAFF'), requirePermission('workers:edit')] }, createShiftHandler);
}
