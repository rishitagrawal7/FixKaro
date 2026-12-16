import { FastifyInstance } from 'fastify';
import { requireAuth, requireRole } from '../middleware/auth.middleware.js';
import { confirmWebBookingHoldHandler, holdWebBooking, listWebBookingHoldsHandler, rejectWebBookingHoldHandler } from '../controllers/web-booking-hold.controller.js';
import { lateFeeNotice } from '../services/late-fee.service.js';
import {
  getBookingQuoteHandler,
  createBookingHandler,
  getBookingByIdHandler,
  getCustomerBookingsHandler,
  submitBookingReviewHandler,
  getBookingReviewHandler,
  uploadReviewPhotoHandler,
  getBookingTrackingHandler,
  getBookingAvailableSlotsHandler,
  checkBookingAvailabilityHandler,
  rescheduleBookingHandler,
  getBookingRescheduleHistoryHandler,
  customerReportWorkerNoShowHandler,
  cancelCustomerBookingHandler,
  updateWorkerJobProgressHandler,
  customerConfirmServiceHandler,
  createCustomerDisputeHandler,
  getCustomerDisputesHandler,
  addCustomerDisputeMessageHandler,
  resolveCustomerDisputeHandler,
  expireUnpaidBookingsHandler,
  getCustomerExtraWorkQuotesHandler,
  customerRespondExtraWorkQuoteHandler,
} from '../controllers/booking.controller.js';

export async function bookingRoutes(fastify: FastifyInstance) {
  const customerAuth = [requireAuth, requireRole('CUSTOMER', 'ADMIN')];

  fastify.get('/api/v1/customer/late-fee', { preHandler: [requireAuth, requireRole('CUSTOMER')] }, async (request, reply) =>
    reply.send({ success: true, data: await lateFeeNotice((fastify as any).prisma, request.user!.userId) }));
  fastify.post('/api/v1/bookings/quote', { preHandler: customerAuth }, getBookingQuoteHandler);
  fastify.post('/api/v1/bookings', { preHandler: [...customerAuth, holdWebBooking] }, createBookingHandler); // a browser's booking waits for the app
  fastify.get('/api/v1/customer/web-bookings', { preHandler: customerAuth }, listWebBookingHoldsHandler);
  fastify.post('/api/v1/customer/web-bookings/:id/confirm', { preHandler: customerAuth }, confirmWebBookingHoldHandler);
  fastify.post('/api/v1/customer/web-bookings/:id/reject', { preHandler: customerAuth }, rejectWebBookingHoldHandler);
  fastify.get('/api/v1/bookings/:id', { preHandler: [requireAuth] }, getBookingByIdHandler);
  fastify.get('/api/v1/bookings/:id/tracking', { preHandler: [requireAuth] }, getBookingTrackingHandler);
  fastify.get('/api/v1/bookings/:id/available-slots', { preHandler: customerAuth }, getBookingAvailableSlotsHandler);
  fastify.post('/api/v1/bookings/availability-check', { preHandler: customerAuth }, checkBookingAvailabilityHandler);
  fastify.post('/bookings/availability-check', { preHandler: customerAuth }, checkBookingAvailabilityHandler);
  fastify.post('/api/v1/bookings/:id/reschedule', { preHandler: customerAuth }, rescheduleBookingHandler);
  fastify.get('/api/v1/bookings/:id/reschedule-history', { preHandler: [requireAuth] }, getBookingRescheduleHistoryHandler);
  fastify.post('/api/v1/bookings/:id/worker-no-show', { preHandler: customerAuth }, customerReportWorkerNoShowHandler);
  fastify.post('/api/v1/bookings/:id/cancel', { preHandler: customerAuth }, cancelCustomerBookingHandler);
  fastify.patch('/api/v1/bookings/:id/progress', { preHandler: [requireAuth, requireRole('WORKER', 'ADMIN')] }, updateWorkerJobProgressHandler);
  fastify.post('/api/v1/bookings/:id/confirm', { preHandler: customerAuth }, customerConfirmServiceHandler);
  fastify.post('/api/v1/bookings/:id/dispute', { preHandler: customerAuth }, createCustomerDisputeHandler);
  fastify.get('/api/v1/bookings/:id/disputes', { preHandler: [requireAuth] }, getCustomerDisputesHandler);
  fastify.post('/api/v1/bookings/:id/disputes/:ticketId/messages', { preHandler: [requireAuth] }, addCustomerDisputeMessageHandler);
  fastify.patch('/api/v1/bookings/:id/disputes/:ticketId/resolve', { preHandler: [requireAuth, requireRole('ADMIN', 'STAFF')] }, resolveCustomerDisputeHandler);
  fastify.get('/api/v1/bookings', { preHandler: customerAuth }, getCustomerBookingsHandler);
  fastify.post('/api/v1/bookings/:id/review', { preHandler: customerAuth }, submitBookingReviewHandler);
  fastify.get('/api/v1/bookings/:id/review', { preHandler: [requireAuth] }, getBookingReviewHandler);
  fastify.post('/api/v1/bookings/upload-photo', { preHandler: customerAuth }, uploadReviewPhotoHandler);
  fastify.post('/api/v1/bookings/expire-unpaid', { preHandler: [requireAuth, requireRole('ADMIN')] }, expireUnpaidBookingsHandler);
  fastify.get('/api/v1/bookings/:id/extra-work-quotes', { preHandler: [requireAuth] }, getCustomerExtraWorkQuotesHandler);
  fastify.post('/api/v1/bookings/:id/extra-work-quotes/:quoteId/respond', { preHandler: customerAuth }, customerRespondExtraWorkQuoteHandler);
}
