import { FastifyInstance } from 'fastify';
import { requireAuth } from '../middleware/auth.middleware.js';
import {
  getBookingQuoteHandler,
  createBookingHandler,
  getBookingByIdHandler,
  getCustomerBookingsHandler,
  submitBookingReviewHandler,
  getBookingReviewHandler,
  uploadReviewPhotoHandler,
  getBookingTrackingHandler,
  rescheduleBookingHandler,
  customerReportWorkerNoShowHandler,
  cancelCustomerBookingHandler,
  updateWorkerJobProgressHandler,
  customerConfirmServiceHandler,
  createCustomerDisputeHandler,
  getCustomerDisputesHandler,
  addCustomerDisputeMessageHandler,
  resolveCustomerDisputeHandler,
} from '../controllers/booking.controller.js';

export async function bookingRoutes(fastify: FastifyInstance) {
  fastify.post('/api/v1/bookings/quote', { preHandler: [requireAuth] }, getBookingQuoteHandler);
  fastify.post('/api/v1/bookings', { preHandler: [requireAuth] }, createBookingHandler);
  fastify.get('/api/v1/bookings/:id', { preHandler: [requireAuth] }, getBookingByIdHandler);
  fastify.get('/api/v1/bookings/:id/tracking', { preHandler: [requireAuth] }, getBookingTrackingHandler);
  fastify.post('/api/v1/bookings/:id/reschedule', { preHandler: [requireAuth] }, rescheduleBookingHandler);
  fastify.post('/api/v1/bookings/:id/worker-no-show', { preHandler: [requireAuth] }, customerReportWorkerNoShowHandler);
  fastify.post('/api/v1/bookings/:id/cancel', { preHandler: [requireAuth] }, cancelCustomerBookingHandler);
  fastify.patch('/api/v1/bookings/:id/progress', { preHandler: [requireAuth] }, updateWorkerJobProgressHandler);
  fastify.post('/api/v1/bookings/:id/confirm', { preHandler: [requireAuth] }, customerConfirmServiceHandler);
  fastify.post('/api/v1/bookings/:id/dispute', { preHandler: [requireAuth] }, createCustomerDisputeHandler);
  fastify.get('/api/v1/bookings/:id/disputes', { preHandler: [requireAuth] }, getCustomerDisputesHandler);
  fastify.post('/api/v1/bookings/:id/disputes/:ticketId/messages', { preHandler: [requireAuth] }, addCustomerDisputeMessageHandler);
  fastify.patch('/api/v1/bookings/:id/disputes/:ticketId/resolve', { preHandler: [requireAuth] }, resolveCustomerDisputeHandler);
  fastify.get('/api/v1/bookings', { preHandler: [requireAuth] }, getCustomerBookingsHandler);
  fastify.post('/api/v1/bookings/:id/review', { preHandler: [requireAuth] }, submitBookingReviewHandler);
  fastify.get('/api/v1/bookings/:id/review', { preHandler: [requireAuth] }, getBookingReviewHandler);
  fastify.post('/api/v1/bookings/upload-photo', { preHandler: [requireAuth] }, uploadReviewPhotoHandler);
}
