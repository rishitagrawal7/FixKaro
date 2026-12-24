import { FastifyInstance } from 'fastify';
import { getCustomerNotificationsHandler } from '../controllers/customer-notifications.controller.js';
import { requireAuth, requireRole } from '../middleware/auth.middleware.js';
import { requireStepUp } from '../services/step-up.service.js';
import { withdrawConsentHandler } from '../services/privacy.service.js';
import { listCustomerSessionsHandler, revokeCustomerSessionHandler, revokeOtherCustomerSessionsHandler } from '../controllers/customer-session.controller.js';
import {
  getProfileHandler,
  updateProfileHandler,
  registerCustomerFcmTokenHandler,
  deregisterCustomerFcmTokenHandler,
  requestCustomerAccountDeletionHandler,
  getCustomerMaintenanceCalendarHandler,
  toggleMaintenanceReminderHandler,
  getCustomerServicePassportHandler,
  getCustomerSavedBundlesHandler,
  createCustomerSavedBundleHandler,
  deleteCustomerSavedBundleHandler,
  getCustomerPreferenceProfileHandler,
  updateCustomerPreferenceProfileHandler,
  verifyAssignedWorkerHandler,
  reportSuspiciousWorkerHandler,
} from '../controllers/customer-profile.controller.js';
import {
  getFavoritesHandler,
  addFavoriteHandler,
  removeFavoriteHandler,
} from '../controllers/customer-favorites.controller.js';

export async function customerProfileRoutes(fastify: FastifyInstance) {
  fastify.post('/api/v1/consent/withdraw', { preHandler: [requireAuth, requireRole('CUSTOMER', 'WORKER')] }, withdrawConsentHandler);
  fastify.get('/api/v1/profile', { preHandler: [requireAuth] }, getProfileHandler);
  fastify.patch('/api/v1/profile', { preHandler: [requireAuth] }, updateProfileHandler);
  fastify.get('/api/v1/customer/notifications', { preHandler: [requireAuth, requireRole('CUSTOMER')] }, getCustomerNotificationsHandler);
  fastify.post('/api/v1/customer/notifications/fcm-token', { preHandler: [requireAuth] }, registerCustomerFcmTokenHandler);
  fastify.delete('/api/v1/customer/notifications/fcm-token', { preHandler: [requireAuth] }, deregisterCustomerFcmTokenHandler);
  fastify.delete('/api/v1/profile', { preHandler: [requireAuth, requireRole('CUSTOMER'), requireStepUp('DELETE')] }, requestCustomerAccountDeletionHandler);
  fastify.post('/api/v1/profile/account/delete', { preHandler: [requireAuth, requireRole('CUSTOMER'), requireStepUp('DELETE')] }, requestCustomerAccountDeletionHandler);

  // The person's own sessions: see where they are signed in, and end any of them
  fastify.get('/api/v1/customer/sessions', { preHandler: [requireAuth, requireRole('CUSTOMER')] }, listCustomerSessionsHandler);
  fastify.post('/api/v1/customer/sessions/revoke', { preHandler: [requireAuth, requireRole('CUSTOMER')] }, revokeCustomerSessionHandler);
  fastify.post('/api/v1/customer/sessions/revoke-others', { preHandler: [requireAuth, requireRole('CUSTOMER')] }, revokeOtherCustomerSessionsHandler);

  // 1. Service Maintenance Calendar
  fastify.get('/api/v1/customer/maintenance-calendar', { preHandler: [requireAuth] }, getCustomerMaintenanceCalendarHandler);
  fastify.post('/api/v1/customer/maintenance-calendar/:serviceId/reminder', { preHandler: [requireAuth] }, toggleMaintenanceReminderHandler);

  // 2. Service Passport (Property Service Records)
  fastify.get('/api/v1/customer/service-passport', { preHandler: [requireAuth] }, getCustomerServicePassportHandler);

  // 3. Saved Service Bundles
  fastify.get('/api/v1/customer/saved-bundles', { preHandler: [requireAuth] }, getCustomerSavedBundlesHandler);
  fastify.post('/api/v1/customer/saved-bundles', { preHandler: [requireAuth] }, createCustomerSavedBundleHandler);
  fastify.delete('/api/v1/customer/saved-bundles/:bundleId', { preHandler: [requireAuth] }, deleteCustomerSavedBundleHandler);

  // 4. Customer Preference Profile
  fastify.get('/api/v1/customer/preference-profile', { preHandler: [requireAuth] }, getCustomerPreferenceProfileHandler);
  fastify.patch('/api/v1/customer/preference-profile', { preHandler: [requireAuth] }, updateCustomerPreferenceProfileHandler);

  // 5. Trust & Service Verification Center
  fastify.get('/api/v1/customer/verify-worker/:workerId', { preHandler: [requireAuth] }, verifyAssignedWorkerHandler);
  fastify.post('/api/v1/customer/verify-worker/:workerId/report-suspicious', { preHandler: [requireAuth] }, reportSuspiciousWorkerHandler);

  // 6. Server-side Favorites
  fastify.get('/api/v1/customer/favorites', { preHandler: [requireAuth] }, getFavoritesHandler);
  fastify.post('/api/v1/customer/favorites/:serviceId', { preHandler: [requireAuth] }, addFavoriteHandler);
  fastify.delete('/api/v1/customer/favorites/:serviceId', { preHandler: [requireAuth] }, removeFavoriteHandler);
}
