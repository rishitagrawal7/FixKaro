// Strings of the customer website (features/customer_web).
// Keys are namespaced by screen, e.g. 'web.booking.confirm'. Placeholders look like {amount}.
// Every key must exist in both 'en' and 'hi' (test/l10n_test.dart checks).

const customerWebStrings = <String, Map<String, String>>{
  'en': {
    'web.booking_details.cancelled_refund_failed':
        'Booking cancelled, but your refund could not be sent. Please contact support to get it.',
    'web.booking_details.cancelled_refund_confirming':
        'Booking cancelled. Your refund is being confirmed with the bank; you do not need to do anything.',
    'web.booking.youpi_done': 'I have paid',
    'web.booking.youpi_open_upi': 'Open UPI payment',
    'web.booking.youpi_pay_body': 'Pay exactly {amount}, including the paise, so we can match your payment. Your booking is confirmed once the payment reaches us.',
    'web.booking.youpi_pay_title': 'Pay {amount} by UPI',
    'web.booking.youpi_pay_cash': 'Pay cash instead',
    'web.booking.youpi_cash_failed': 'Your booking is saved, but it could not be changed to cash. {reason}',
    'web.booking.youpi_unavailable': 'UPI is not available right now',
    'web.booking.youpi_disclosure': 'UPI pilot: you pay our UPI ID {vpa} from your own UPI app. Confirmation can take up to {minutes} minutes, or longer if the bank message is late. Refunds are not automatic; our team sends them by hand. UPI is limited to {cap} per booking. You can pay cash instead.',
    'web.booking.upi_sandbox': 'UPI (pilot)',
    'web.booking.pincode_hint': 'e.g. 474001',
    'web.cart.saved': 'Saved',
    'web.booking.confirming': 'Confirming...',
    'web.booking.express_duration': '30-45 mins (Express Priority)',
    'web.support.cat_other': 'Other Service Issue',
    'web.support.cat_warranty': '30-Day Warranty & Rework Claim',
    'web.support.cat_payment': 'Payment, Refunds & Invoices',
    'web.support.cat_delay': 'Technician Delay / No Show',
    'web.support.cat_booking': 'Booking & Scheduling',
    'web.booking_details.issue_other': 'Other',
    'web.booking_details.issue_wrong': 'Wrong Service',
    'web.booking_details.issue_incomplete': 'Work Incomplete',
    'web.booking_details.issue_damaged': 'Item Damaged',
    'web.booking_details.issue_misconduct': 'Technician Misconduct',
    'web.booking_details.issue_quality': 'Poor Quality',
    'web.booking_details.reason_other': 'Other reason',
    'web.booking_details.reason_fee': 'Service fee higher than expected',
    'web.booking_details.reason_alternative': 'Found another repair alternative',
    'web.booking_details.reason_delayed': 'Technician delayed / Slot inconvenient',
    'web.booking_details.reason_mistake': 'Booked by mistake',
    'web.booking_details.reason_plans': 'Change of plans / Want to reschedule',
    'web.rating.tag_pricing': 'Transparent Pricing',
    'web.rating.tag_value': 'Great Value',
    'web.rating.tag_fast': 'Fast Repair',
    'web.rating.tag_polite': 'Polite Specialist',
    'web.rating.tag_clean_work': 'Clean Work',
    'web.rating.tag_on_time': 'On Time',
    'web.catalog.all_services': 'All Services',
    'web.address.10_digit_mobile_number_for':
        '10-digit mobile number for delivery/service updates',
    'web.address.6_digits': '6 digits',
    'web.address.add_new_service_address': 'Add New Service Address',
    'web.address.address_label': 'Address Label',
    'web.address.alternate_contact_number_optional':
        'Alternate Contact Number (Optional)',
    'web.address.are_you_sure_you_want':
        'Are you sure you want to remove "{title}" from your saved addresses?',
    'web.address.area_locality': 'Area / Locality *',
    'web.address.building_society': 'Building / Society',
    'web.address.city': 'City *',
    'web.address.custom_label': 'Custom Label',
    'web.address.delete': 'Delete',
    'web.address.delete_address': 'Delete Address',
    'web.address.e_g_402_block_b': 'e.g. 402, Block B',
    'web.address.e_g_connaught_place_indirapuram':
        'e.g. Connaught Place, Indirapuram',
    'web.address.e_g_delhi': 'e.g. Delhi',
    'web.address.e_g_main_ring_road': 'e.g. Main Ring Road, Sector 62',
    'web.address.e_g_near_metro_gate': 'e.g. Near Metro Gate 2',
    'web.address.e_g_sunshine_heights': 'e.g. Sunshine Heights',
    'web.address.e_g_vacation_home_sister':
        'e.g. Vacation Home, Sister\'s Flat',
    'web.address.edit_saved_address': 'Edit Saved Address',
    'web.address.failed_to_delete_address_please':
        'Failed to delete address. Please try again.',
    'web.address.failed_to_save_address_to':
        'Failed to save address to server. Please check your network and retry.',
    'web.address.flat_house_no': 'Flat / House No. *',
    'web.address.landmark_optional': 'Landmark (Optional)',
    'web.address.pin_code': 'PIN Code *',
    'web.address.pin_code_is_not_serviceable':
        'PIN Code is not serviceable yet.',
    'web.address.please_enter_a_name_for':
        'Please enter a name for this address',
    'web.address.please_enter_a_valid_6':
        'Please enter a valid 6-digit Indian PIN code.',
    'web.address.please_enter_street_name_or':
        'Please enter street name or sector',
    'web.address.please_sign_in_with_your':
        'Please sign in with your mobile number to save your address.',
    'web.address.pre_select_this_address_for':
        'Pre-select this address for 1-click checkout',
    'web.address.required': 'Required',
    'web.address.set_as_default_service_address':
        'Set as Default Service Address',
    'web.address.state': 'State *',
    'web.address.street_road_sector': 'Street / Road / Sector *',
    'web.address.update_address': 'Update Address',
    'web.address.where_should_our_verified_professional':
        'Where should our verified professional arrive?',
    'web.auth.6_digit_otp_code': '6-Digit OTP Code',
    'web.auth.6_digit_otp_dispatched_to': '6-digit OTP dispatched to {phone}.',
    'web.auth.by_continuing_you_agree_to':
        'By continuing, you agree to FixKaro\'s Terms of Service and Privacy Policy.',
    'web.auth.continue_with_phone': 'Continue with Phone',
    'web.auth.customer_login': 'Customer Login',
    'web.auth.invalid_or_expired_otp_code':
        'Invalid or expired OTP code. Please check and retry.',
    'web.auth.mobile_phone_number': 'Mobile Phone Number',
    'web.auth.network_timeout_during_verification_please':
        'Network timeout during verification. Please retry.',
    'web.auth.please_enter_a_valid_6': 'Please enter a valid 6-digit OTP code.',
    'web.auth.please_enter_your_mobile_number':
        'Please enter your mobile number.',
    'web.auth.resend_otp': 'Resend OTP',
    'web.auth.secure_otp_authentication': 'Secure OTP authentication',
    'web.auth.send_otp': 'Send OTP',
    'web.auth.too_many_attempts_please_wait':
        'Too many attempts. Please wait a minute and retry.',
    'web.auth.unable_to_send_otp_please':
        'Unable to send OTP. Please check your connection and retry.',
    'web.auth.verify_log_in': 'Verify & Log In',
    'web.booking.1_select_service_tier': '1. Select Service Tier',
    'web.booking.2_service_address': '2. Service Address',
    'web.booking.30_day_service_warranty': '30-Day Service Warranty',
    'web.booking.30_day_warranty': '30-Day Warranty',
    'web.booking.3_select_date_time_slot': '3. Select Date & Time Slot',
    'web.booking.4_booking_review_quote': '4. Booking Review & Quote',
    'web.booking.address': 'Address',
    'web.booking.address_options': 'Address options',
    'web.booking.apply': 'Apply',
    'web.booking.are_you_sure_you_want':
        'Are you sure you want to remove "{title}" from saved addresses?',
    'web.booking.back': 'Back',
    'web.booking.background_checked_trained_professional':
        'Background-checked, trained professional.',
    'web.booking.base_service_price': 'Base Service Price',
    'web.booking.book_a_repair': 'Book a Repair',
    'web.booking.booking_confirmed': 'Booking Confirmed!',
    'web.booking.booking_creation_failed_please_check':
        'Booking creation failed. Please check your network connection and retry.',
    'web.booking.booking_for_family_member_or':
        'Booking for family member or friend',
    'web.booking.booking_id_copied_to_clipboard':
        'Booking ID copied to clipboard!',
    'web.booking.card': 'Card',
    'web.booking.change': 'Change',
    'web.booking.confirm_request_specialist': 'Confirm & Request Specialist',
    'web.booking.confirmed': 'CONFIRMED',
    'web.booking.could_not_check_this_pin':
        'Could not check this PIN code. Please try again.',
    'web.booking.could_not_get_the_price':
        'Could not get the price. Please check your connection.',
    'web.booking.could_not_get_the_price_2':
        'Could not get the price. Please try again.',
    'web.booking.coupon': 'Coupon',
    'web.booking.coupon_applied': 'Coupon applied: {appliedCoupon}',
    'web.booking.custom': 'Custom: {day}/{month}, {formattedTime}',
    'web.booking.custom_appointment_must_be_scheduled':
        'Custom appointment must be scheduled at least 2 hours in advance.',
    'web.booking.custom_slot': 'Custom Slot',
    'web.booking.default': 'Default',
    'web.booking.delete': 'Delete',
    'web.booking.delete_address': 'Delete Address',
    'web.booking.e_g_12th_main_indiranagar': 'e.g. 12th Main, Indiranagar',
    'web.booking.e_g_flat_402_lotus': 'e.g. Flat 402, Lotus Heights',
    'web.booking.each': '₹{computeUnitPrice} each',
    'web.booking.edit_address': 'Edit Address',
    'web.booking.enter_coupon': 'Enter coupon',
    'web.booking.express_fee': 'Express fee',
    'web.booking.express_if_chosen': 'Express, if chosen',
    'web.booking.express_priority': 'Express Priority',
    'web.booking.express_priority_dispatch_subject_to':
        'Express Priority Dispatch (subject to availability)',
    'web.booking.fixkaro_service_guarantee': 'FixKaro Service Guarantee',
    'web.booking.fixkaro_verified': 'FixKaro Verified',
    'web.booking.fixkaro_verified_specialists_operate_in':
        'FixKaro verified specialists operate in your area.',
    'web.booking.fixkaro_verified_technician': 'FixKaro Verified Technician',
    'web.booking.flat_house_building': 'Flat / House / Building',
    'web.booking.flexible_timing': 'Flexible timing',
    'web.booking.fri': 'Fri',
    'web.booking.from': 'from {price}',
    'web.booking.grand_total': 'Grand Total',
    'web.booking.gst_18': 'GST ({gst}%)',
    'web.booking.including_all_taxes_and_fees': 'Including all taxes and fees',
    'web.booking.message_me_before_arriving': 'Message me before arriving',
    'web.booking.mins': '{durationMinutes} mins',
    'web.booking.mobile_number_10_digits': 'Mobile Number (10 digits)',
    'web.booking.mon': 'Mon',
    'web.booking.more': '{name} + {cartItemsCount} more',
    'web.booking.next_choose_address': 'Next: Choose Address',
    'web.booking.next_choose_date_time': 'Next: Choose Date & Time',
    'web.booking.next_review_summary': 'Next: Review Summary',
    'web.booking.not_satisfied_we_make_it': 'Not satisfied? We make it right.',
    'web.booking.pay_on_completion': 'Pay on Completion',
    'web.booking.pay_via': 'Pay via:',
    'web.booking.payment': 'Payment',
    'web.booking.payment_failed': 'Payment Failed',
    'web.booking.payment_failed_you_can_retry':
        'Payment failed. You can retry or switch to Pay on Completion.',
    'web.booking.pin_code': 'PIN Code',
    'web.booking.pincode_auto_checks_coverage': 'Pincode auto-checks coverage',
    'web.booking.pincode_must_be_exactly_6':
        'Pincode must be exactly 6 digits.',
    'web.booking.please_enter_a_valid_10':
        'Please enter a valid 10-digit phone number for recipient.',
    'web.booking.please_enter_recipient_full_name':
        'Please enter recipient full name.',
    'web.booking.please_enter_your_6_digit':
        'Please enter your 6-digit pincode.',
    'web.booking.please_enter_your_city': 'Please enter your city.',
    'web.booking.please_enter_your_flat_house':
        'Please enter your flat/house number and street address.',
    'web.booking.please_provide_complete_service_address':
        'Please provide complete service address details.',
    'web.booking.please_sign_in_with_your':
        'Please sign in with your mobile number to confirm your booking.',
    'web.booking.please_specify_the_custom_relationship':
        'Please specify the custom relationship.',
    'web.booking.previous_step': 'Previous Step',
    'web.booking.priority_dispatch_where_available_the':
        'Priority dispatch, where available. The fee is shown before you confirm.',
    'web.booking.promo_discount': 'Promo Discount ({code})',
    'web.booking.qty': '{selectedOption} (Qty: {quantity})',
    'web.booking.quantity': 'Quantity: ',
    'web.booking.recipient_name': 'Recipient Name *',
    'web.booking.regular_scheduled_repair_during_business':
        'Regular scheduled repair during business hours with standard diagnostic.',
    'web.booking.relationship': 'Relationship',
    'web.booking.remove_coupon': 'Remove Coupon',
    'web.booking.retry': 'Retry',
    'web.booking.same_issue_recurs_within_30':
        'Same issue recurs within 30 days? We return at no extra cost.',
    'web.booking.sat': 'Sat',
    'web.booking.satisfaction_promise': 'Satisfaction Promise',
    'web.booking.schedule': 'Schedule',
    'web.booking.scheduled_slot': 'Scheduled Slot',
    'web.booking.select_preferred_appointment_date':
        'Select preferred appointment date',
    'web.booking.select_preferred_appointment_time':
        'Select preferred appointment time',
    'web.booking.service': 'Service',
    'web.booking.service_location': 'Service Location',
    'web.booking.service_price': 'Service price',
    'web.booking.service_rate_card_pricing': 'Service Rate Card & Pricing',
    'web.booking.service_tier': 'Service & Tier',
    'web.booking.services_combined_booking':
        '{cartItemsCount} services combined booking',
    'web.booking.set_as_default': 'Set as Default',
    'web.booking.sorry_this_pincode_is_currently':
        'Sorry, this pincode is currently outside our service area.',
    'web.booking.specify_relationship_e_g_brother':
        'Specify Relationship (e.g. Brother)',
    'web.booking.status': 'Status',
    'web.booking.street_area_landmark': 'Street / Area / Landmark',
    'web.booking.summary_pay': 'Summary & Pay',
    'web.booking.sun': 'Sun',
    'web.booking.taxes_gst': 'Taxes & GST',
    'web.booking.text': '{quantity}',
    'web.booking.text_2': '{formattedDate} • {timeSlot}',
    'web.booking.text_3': '₹{totalPrice} ({paymentMethod})',
    'web.booking.the_final_price_is_please':
        'The final price is ₹{computePayableAmount}. Please confirm again.',
    'web.booking.thu': 'Thu',
    'web.booking.tier': 'Tier',
    'web.booking.track_live_booking_status': 'Track Live Booking Status',
    'web.booking.try_again': 'Try again',
    'web.booking.tue': 'Tue',
    'web.booking.unable_to_save_address_to':
        'Unable to save address to server. Please check your network connection and retry.',
    'web.booking.use_standard_service': 'Use standard service',
    'web.booking.verifying_service_eligibility_in_your':
        'Verifying service eligibility in your area...',
    'web.booking.view_available_offers': 'View Available Offers',
    'web.booking.view_in_my_bookings': 'View in My Bookings',
    'web.booking.view_receipt': 'View receipt',
    'web.booking.wed': 'Wed',
    'web.booking.you_see_the_exact_price':
        'You see the exact price before you confirm.',
    'web.booking.your_service_request_has_been':
        'Your service request has been received by our dispatch team.',
    'web.booking_details.30_day_service_warranty': '30-Day Service Warranty',
    'web.booking_details.are_you_sure_you_want':
        'Are you sure you want to cancel booking #{bookingId}? Free cancellation applies before technician dispatch.',
    'web.booking_details.assigned_service_specialist':
        'Assigned Service Specialist',
    'web.booking_details.background_checked_trained_professional':
        'Background-checked, trained professional.',
    'web.booking_details.base_service_charge': 'Base Service Charge',
    'web.booking_details.bill_details': 'Bill details',
    'web.booking_details.book_again': 'Book Again',
    'web.booking_details.booking': 'Booking {displayReference}',
    'web.booking_details.booking_cancelled_successfully':
        'Booking cancelled successfully.',
    'web.booking_details.booking_cancelled_your_refund_will':
        'Booking cancelled. Your refund will go to your original payment method.',
    'web.booking_details.booking_overview': 'Booking Overview',
    'web.booking_details.booking_rescheduled_to':
        'Booking rescheduled to {day}/{month} ({selectedSlot})',
    'web.booking_details.cancelled': 'Booking was cancelled.',
    'web.booking_details.cancelled_with_reason':
        'Booking was cancelled: {reason}',
    'web.booking_details.chat_with_specialist': 'Chat with Specialist',
    'web.booking_details.checking_specialist_availability':
        'Checking specialist availability...',
    'web.booking_details.choose_a_convenient_date_and':
        'Choose a convenient date and time slot for #{bookingId}. Our specialist schedule will be verified in real time.',
    'web.booking_details.complaint_filed': 'Complaint Filed',
    'web.booking_details.confirm_cancellation': 'Confirm Cancellation',
    'web.booking_details.confirm_reschedule': 'Confirm Reschedule',
    'web.booking_details.contact_support_if_you_have':
        'Contact support if you have any concern',
    'web.booking_details.could_not_cancel_the_booking':
        'Could not cancel the booking. Please try again.',
    'web.booking_details.describe_the_issue_in_detail':
        'Describe the issue in detail...',
    'web.booking_details.doorstep_verification_pin':
        'Doorstep Verification PIN',
    'web.booking_details.estimated_arrival_countdown':
        'Estimated Arrival Countdown',
    'web.booking_details.express_fee': 'Express fee',
    'web.booking_details.extra_work': 'Extra work',
    'web.booking_details.failed_to_reschedule': 'Failed to reschedule: {e}',
    'web.booking_details.file_a_complaint_dispute':
        'File a Complaint / Dispute',
    'web.booking_details.fixkaro_has_checked_this_professional':
        'FixKaro has checked this professional\'s identity documents',
    'web.booking_details.fixkaro_verified_technician':
        'FixKaro Verified Technician',
    'web.booking_details.id_verified': 'ID verified',
    'web.booking_details.id_verified_by_fixkaro': 'ID verified by FixKaro',
    'web.booking_details.issue_type': 'Issue Type',
    'web.booking_details.jobs_completed': '•  {completedJobs} jobs completed',
    'web.booking_details.keep_booking': 'Keep Booking',
    'web.booking_details.live_map': 'Live Map →',
    'web.booking_details.live_tracking': 'Live Tracking',
    'web.booking_details.net_amount': 'Net Amount',
    'web.booking_details.new_on_fixkaro': 'New on FixKaro',
    'web.booking_details.not_satisfied_we_make_it':
        'Not satisfied? We make it right.',
    'web.booking_details.pay_invoice': 'Pay now',
    'web.booking_details.payment': 'Payment: {paymentStatus}',
    'web.booking_details.please_describe_the_cancellation_reason':
        'Please describe the cancellation reason...',
    'web.booking_details.rate_repair': 'Rate Repair',
    'web.booking_details.rating': '{rating} rating',
    'web.booking_details.reason_for_cancellation': 'Reason for Cancellation',
    'web.booking_details.report_an_issue': 'Report an Issue',
    'web.booking_details.reschedule': 'Reschedule',
    'web.booking_details.same_issue_within_30_days':
        'Same issue within 30 days? We return at no extra cost.',
    'web.booking_details.satisfaction_promise': 'Satisfaction Promise',
    'web.booking_details.select_new_date': 'Select New Date',
    'web.booking_details.share_this_4_digit_code':
        'Share this 4-digit code with your specialist upon arrival:',
    'web.booking_details.slot_conflict_detected_please_select':
        'Slot conflict detected. Please select another slot.',
    'web.booking_details.slot_unavailable_due_to_schedule':
        'Slot unavailable due to schedule conflict.',
    'web.booking_details.specialist_has_an_overlapping_booking':
        'Specialist has an overlapping booking during this slot.',
    'web.booking_details.specialist_is_available_for_this':
        'Specialist is available for this slot',
    'web.booking_details.specialist_profile': 'Specialist Profile',
    'web.booking_details.submit_complaint': 'Submit Complaint',
    'web.booking_details.suggested_available_slots':
        'Suggested available slots:',
    'web.booking_details.taxes_gst': 'Taxes & GST',
    'web.booking_details.technician_window_open': 'Technician Window Open',
    'web.booking_details.text': '₹{total}',
    'web.booking_details.text_2': '{day}/{month}/{year}',
    'web.booking_details.this_slot_was_just_booked':
        'This slot was just booked by another customer.',
    'web.booking_details.tomorrow': 'Tomorrow',
    'web.booking_details.trust_verification': 'Trust & Verification',
    'web.booking_details.unable_to_confirm_reschedule_slot':
        'Unable to confirm reschedule. Slot may no longer be available.',
    'web.booking_details.verification_in_progress': 'Verification in progress',
    'web.booking_details.view_receipt': 'View receipt',
    'web.booking_details.visit_in_day': 'Visit in {days} day ({timeSlot})',
    'web.booking_details.visit_in_days': 'Visit in {days} days ({timeSlot})',
    'web.booking_details.visit_in_h_m_s':
        'Visit in {hours}h {minutes}m {seconds}s',
    'web.booking_details.visit_in_m_s': 'Visit in {minutes}m {seconds}s',
    'web.booking_details.warranty_guarantee': 'Warranty & Guarantee',
    'web.booking_details.we_are_finding_your_professional':
        'We are finding your professional',
    'web.booking_details.you_were_not_charged': 'You were not charged.',
    'web.booking_details.your_complaint_has_been_registered':
        'Your complaint has been registered. Our team will review it.',
    'web.booking_details.your_refund_is_on_its':
        'Your refund is on its way to your original payment method.',
    'web.booking_details.your_refund_was_sent_to':
        'Your refund was sent to your original payment method.',
    'web.booking_details.your_specialist_should_be_arriving':
        'Your specialist should be arriving now!',
    'web.bottom_nav.chat': 'Chat',
    'web.bottom_nav.services': 'Services',
    'web.bottom_nav.tracking': 'Tracking',
    'web.cart.add_note': 'Add note',
    'web.cart.any_special_instructions_for_this':
        'Any special instructions for this service...',
    'web.cart.apply': 'Apply',
    'web.cart.book_services': 'Book {activeItemsCount} Services',
    'web.cart.browse_services': 'Browse Services',
    'web.cart.coupon': 'Coupon',
    'web.cart.coupon_applied': 'Coupon applied: {appliedCoupon}',
    'web.cart.enter_coupon': 'Enter coupon',
    'web.cart.estimated_total': 'Estimated Total',
    'web.cart.explore_our_catalog_and_add':
        'Explore our catalog and add repairs or maintenance services to your cart.',
    'web.cart.item_selected_many': '{count} items selected',
    'web.cart.item_selected_one': '{count} item selected',
    'web.cart.items_subtotal': 'Items Subtotal',
    'web.cart.no_services_added': 'No services added',
    'web.cart.proceed_to_book': 'Proceed to Book',
    'web.cart.promo_discount': 'Promo Discount ({code})',
    'web.cart.remove_coupon': 'Remove Coupon',
    'web.cart.save_for_later': 'Save for later',
    'web.cart.saved_for_later': 'Saved for Later',
    'web.cart.taxes_gst_18': 'Taxes & GST ({gst}%)',
    'web.cart.text': '₹{totalAmount}',
    'web.cart.text_2': '₹{itemTotal}',
    'web.cart.view_available_offers': 'View Available Offers',
    'web.cart.your_cart_is_empty': 'Your cart is empty',
    'web.cart.your_service_cart': 'Your Service Cart',
    'web.catalog.1_hour': '< 1 Hour',
    'web.catalog.all_repair_services': 'All Repair Services',
    'web.catalog.available': '{servicesCount} available',
    'web.catalog.book': 'Book',
    'web.catalog.book_this_service': 'Book This Service',
    'web.catalog.fastest_service': 'Fastest Service',
    'web.catalog.filters': 'Filters:',
    'web.catalog.fixkaro_30_day_rework_guarantee':
        'FixKaro 30-Day Rework Guarantee',
    'web.catalog.highest_rated': 'Highest Rated',
    'web.catalog.most_popular': 'Most Popular',
    'web.catalog.new': 'New',
    'web.catalog.no_services_found_matching_your':
        'No services found matching your criteria',
    'web.catalog.price_high_to_low': 'Price: High to Low',
    'web.catalog.price_low_to_high': 'Price: Low to High',
    'web.catalog.reset': 'Reset',
    'web.catalog.search_by_service_name_keywords':
        'Search by service name, keywords, or repairs...',
    'web.catalog.search_results': 'Search Results',
    'web.catalog.service_catalog': 'Service Catalog',
    'web.catalog.service_count_many': '{count} services',
    'web.catalog.service_count_one': '{count} service',
    'web.catalog.service_overview': 'Service Overview',
    'web.catalog.show_all_services': 'Show All Services',
    'web.catalog.total_estimate': 'Total Estimate',
    'web.catalog.trending': 'Trending:',
    'web.catalog.try_resetting_filters_or_searching':
        'Try resetting filters or searching for another repair type.',
    'web.catalog.under_1000': 'Under ₹1000',
    'web.catalog.under_500': 'Under ₹500',
    'web.catalog.verified_technicians_transparent_billing_and':
        'Verified technicians, transparent billing, and zero surprise fees.',
    'web.chat.booking': 'Booking {displayReference}',
    'web.chat.coordinate_instructions_or_arrival_details':
        'Coordinate instructions or arrival details with {workerName}.',
    'web.chat.flat_house_instructions': 'Flat / House instructions',
    'web.chat.i_am_at_home': 'I am at home',
    'web.chat.job_chat': 'Job chat',
    'web.chat.message_failed_to_deliver_please':
        'Message failed to deliver. Please check your connection and retry.',
    'web.chat.network_error_while_sending_message':
        'Network error while sending message. Please retry.',
    'web.chat.no_messages_yet': 'No messages yet',
    'web.chat.please_message_when_you_arrive': 'Please message when you arrive',
    'web.chat.please_ring_bell': 'Please ring bell',
    'web.chat.refresh_chat': 'Refresh Chat',
    'web.chat.retry': 'Retry',
    'web.chat.type_a_message_to_your': 'Type a message to your specialist...',
    'web.chat.unable_to_load_chat_messages':
        'Unable to load chat messages. Tap to retry.',
    'web.chat.what_is_your_current_eta': 'What is your current ETA?',
    'web.home.60_min_express': '60-MIN EXPRESS',
    'web.home.60_min_express_dispatch': '60-MIN EXPRESS DISPATCH',
    'web.home.a_background_checked_uniformed_technician':
        'A background-checked, uniformed technician arrives with genuine parts, tools, and live GPS arrival tracking right to your door.',
    'web.home.are_spare_parts_included': 'Are spare parts included?',
    'web.home.book_express_repair': 'Book Express Repair',
    'web.home.book_this_service': 'Book This Service',
    'web.home.book_trusted_electricians_plumbers_appliance':
        'Book trusted electricians, plumbers, appliance technicians, and carpenters in minutes with upfront pricing and transparent tracking.',
    'web.home.book_verified_repair_technicians_with':
        'Book verified repair technicians with upfront pricing and live tracking.',
    'web.home.can_i_reschedule_or_cancel': 'Can I reschedule or cancel?',
    'web.home.cancellation_refund_policy': 'Cancellation & Refund Policy',
    'web.home.change': '• Change',
    'web.home.choose_what_you_need_help': 'Choose what you need help with',
    'web.home.choose_your_location': 'Choose your location',
    'web.home.choose_your_service_with_transparent':
        'Choose your service with transparent upfront pricing. Select a preferred date & time slot, or opt for 60-min express dispatch.',
    'web.home.clear_search': 'Clear search',
    'web.home.everything_you_need_to_know':
        'Everything you need to know about our services, guarantees, and pricing',
    'web.home.exclusive_offers_coupons_available':
        'Exclusive Offers & Coupons Available',
    'web.home.expert_home_repairs_delivered_on':
        'Expert Home Repairs.\nDelivered On-Demand.',
    'web.home.explore_catalog': 'Explore Catalog',
    'web.home.explore_service_categories': 'Explore Service Categories',
    'web.home.express_dispatch_in_select_serviceable':
        '*Express dispatch in select serviceable zones; turnaround subject to specialist availability.',
    'web.home.frequently_asked_questions': 'FREQUENTLY ASKED QUESTIONS',
    'web.home.got_questions_we_ve_got': 'Got Questions? We\'ve Got Answers.',
    'web.home.help': 'Help',
    'web.home.help_support': 'Help & support',
    'web.home.home_services_at_your_doorstep':
        'Home services at your doorstep, with the full price before you book.',
    'web.home.how_do_i_pay': 'How do I pay?',
    'web.home.how_fixkaro_works': 'How FixKaro Works',
    'web.home.inspect_the_completed_work_share':
        'Inspect the completed work, share your secret 4-digit completion PIN, pay securely via UPI/Card, and enjoy our 30-Day Guarantee.',
    'web.home.is_there_a_warranty': 'Is there a warranty?',
    'web.home.legal': 'Legal',
    'web.home.most_popular_home_repairs': 'Most Popular Home Repairs',
    'web.home.new': 'New',
    'web.home.no_services_found': 'No services found',
    'web.home.online_when_you_book_or':
        'Online when you book, or in cash after the work is done.',
    'web.home.pay_post_work_with_warranty': 'Pay Post-Work with Warranty',
    'web.home.priority_dispatch': 'Priority dispatch',
    'web.home.priority_dispatch_where_available':
        'Priority dispatch, where available',
    'web.home.privacy_policy': 'Privacy Policy',
    'web.home.save_up_to_flat_100':
        'Save up to Flat ₹100-₹150 OFF on your bookings.',
    'web.home.search': 'Search',
    'web.home.search_fan_repair_leak_fix':
        'Search "Fan Repair", "Leak Fix", "AC Gas"...',
    'web.home.search_results': 'Search results',
    'web.home.search_services': 'Search services...',
    'web.home.see_the_full_price_before': 'See the full price before you book',
    'web.home.select_service_slot': 'Select Service & Slot',
    'web.home.service_location': 'Service Location: {displayName} ({pincode})',
    'web.home.service_overview': 'Service Overview',
    'web.home.services': 'Services',
    'web.home.short_circuit_burst_pipe_water':
        'Short circuit, burst pipe, water pump malfunction, or AC failure? Priority background-verified technicians ready for rapid deployment.',
    'web.home.short_circuit_pipe_burst_water':
        'Short circuit, pipe burst, water motor failure, or AC breakdown? Priority technician dispatched instantly.',
    'web.home.simple_3_step_process': 'SIMPLE 3-STEP PROCESS',
    'web.home.standard_estimate': 'Standard Estimate',
    'web.home.starting_from': 'Starting from',
    'web.home.step': 'STEP {step}',
    'web.home.stress_free_home_repairs_executed':
        'Stress-free home repairs executed by India\'s top certified technicians',
    'web.home.terms_conditions': 'Terms & Conditions',
    'web.home.the_price_covers_the_service':
        'The price covers the service described. If parts or extra work are needed, you get a price in the app and nothing is charged unless you approve it.',
    'web.home.urgent_breakdown_pro_at_doorstep':
        'Urgent Breakdown? Pro at Doorstep in 60 Mins',
    'web.home.urgent_breakdown_pro_at_your':
        'Urgent Breakdown? Pro at Your Doorstep in Under 60 Minutes',
    'web.home.verified_specialist_arrives': 'Verified Specialist Arrives',
    'web.home.view_all': 'View All',
    'web.home.view_deals': 'View Deals',
    'web.home.yes_from_my_bookings_free':
        'Yes, from My Bookings, free of charge until your professional is on the way. After that a cancellation fee applies, which you see before confirming.',
    'web.home.yes_if_the_same_problem':
        'Yes. If the same problem comes back within 30 days, request a free redo from My Bookings.',
    'web.location.apply': 'Apply',
    'web.location.check': 'Check',
    'web.location.check_serviceability_by_pin_code':
        'Check Serviceability by PIN Code',
    'web.location.could_not_check_this_pin':
        'Could not check this PIN code. Please try again.',
    'web.location.could_not_detect_gps_location':
        'Could not detect GPS location automatically. Please enter your PIN code.',
    'web.location.current_active_location': 'Current Active Location',
    'web.location.detecting_via_gps_browser': 'Detecting via GPS / Browser...',
    'web.location.enter_6_digit_pin_e': 'Enter 6-digit PIN (e.g. 474001)',
    'web.location.good_news': 'Good news: we serve {place}.',
    'web.location.name_with_pincode': '{name} ({pincode})',
    'web.location.no_pin_code_for_this': 'No PIN code for this position',
    'web.location.please_enter_a_valid_6':
        'Please enter a valid 6-digit postal PIN code.',
    'web.location.select_service_location': 'Select Service Location',
    'web.location.use_my_current_location': 'Use My Current Location',
    'web.location.we_do_not_serve_this': 'We do not serve this PIN code yet.',
    'web.main.fixkaro_is_currently_undergoing_scheduled':
        'FixKaro is currently undergoing scheduled maintenance. Please check back shortly.',
    'web.main.under_scheduled_maintenance': 'Under Scheduled Maintenance',
    'web.my_bookings.active': '{activeBookingsCount} Active',
    'web.my_bookings.active_2': 'Active',
    'web.my_bookings.all_bookings': 'All Bookings',
    'web.my_bookings.book_a_service': 'Book a Service',
    'web.my_bookings.book_again': 'Book Again',
    'web.my_bookings.booking': 'Booking {displayReference}',
    'web.my_bookings.booking_id_copied_to_clipboard':
        'Booking ID copied to clipboard!',
    'web.my_bookings.chat': 'Chat',
    'web.my_bookings.failed_to_sync_latest_bookings':
        'Failed to sync latest bookings from server.',
    'web.my_bookings.log_in_now': 'Log In Now',
    'web.my_bookings.log_in_to_view_your': 'Log In to View Your Bookings',
    'web.my_bookings.matching_specialist': 'Matching specialist...',
    'web.my_bookings.my_service_bookings': 'My Service Bookings',
    'web.my_bookings.need_a_home_repair_browse':
        'Need a home repair? Browse our catalog and book an expert today.',
    'web.my_bookings.no_bookings_in_this_tab': 'No bookings in this tab',
    'web.my_bookings.pay_now': 'Pay Now',
    'web.my_bookings.rate_fix': 'Rate Fix',
    'web.my_bookings.rated': '{rating} ★ Rated',
    'web.my_bookings.receipt': 'Receipt',
    'web.my_bookings.specialist': 'Specialist: {workerName}',
    'web.my_bookings.status': 'Status: {steps}',
    'web.my_bookings.step_assigned': 'Assigned',
    'web.my_bookings.step_confirmed': 'Confirmed',
    'web.my_bookings.step_in_progress': 'In Progress',
    'web.my_bookings.step_of': 'Step {activeIdx} of {stepsCount}',
    'web.my_bookings.sync_latest_status': 'Sync latest status',
    'web.my_bookings.text': '₹{totalPrice}',
    'web.my_bookings.track_active_repairs_view_booking':
        'Track active repairs, view booking receipts, and connect directly with assigned specialists.',
    'web.my_bookings.track_live': 'Track Live',
    'web.my_bookings.track_live_progress_review_invoices':
        'Track live progress, review invoices, and manage bookings.',
    'web.my_bookings.upcoming': 'Upcoming',
    'web.navbar.admin_mode': 'Admin Mode',
    'web.navbar.administrator': 'Administrator',
    'web.navbar.chat': 'Chat',
    'web.navbar.choose_your_location': 'Choose your location',
    'web.navbar.customer': 'Customer',
    'web.navbar.log_out': 'Log Out',
    'web.navbar.logged_out_of_fixkaro_customer':
        'Logged out of FixKaro Customer Web.',
    'web.navbar.my_bookings': 'My Bookings',
    'web.navbar.offers_deals': 'Offers & Deals',
    'web.navbar.service_location':
        'Service location: {displayName} ({pincode})',
    'web.navbar.services': 'Services',
    'web.navbar.set_location': 'Set location',
    'web.notifications.clear_all': 'Clear all',
    'web.notifications.h_ago': '{inHours}h ago',
    'web.notifications.just_now': 'Just now',
    'web.notifications.m_ago': '{inMinutes}m ago',
    'web.notifications.mark_all_as_read': 'Mark all as read',
    'web.notifications.no_notifications_yet': 'No notifications yet',
    'web.notifications.view_booking': 'View Booking #{bookingId} →',
    'web.notifications.you_will_receive_live_updates':
        'You will receive live updates on your service bookings here.',
    'web.offers.apply': 'Apply',
    'web.offers.apply_promo_codes_for_instant':
        'Apply promo codes for instant savings',
    'web.offers.copy_code': 'Copy Code',
    'web.offers.coupon_code_copied_to_clipboard':
        'Coupon code {code} copied to clipboard!',
    'web.offers.expiring_soon': 'Expiring Soon',
    'web.offers.for_you': 'For You',
    'web.offers.hide_t_c': 'Hide T&C',
    'web.offers.min_order': 'Min. order ₹{minOrderAmount}',
    'web.offers.no_expiry_date': 'No expiry date',
    'web.offers.no_matching_offers_found': 'No matching offers found',
    'web.offers.no_minimum_order': 'No minimum order',
    'web.offers.off': '{value}% OFF',
    'web.offers.off_2': '₹{value} OFF',
    'web.offers.offers_coupons_center': 'Offers & Coupons Center',
    'web.offers.one_coupon_per_booking': 'One coupon per booking.',
    'web.offers.search_promo_code_or_offer': 'Search promo code or offer...',
    'web.offers.text': '{minOrder} • {expiry}',
    'web.offers.up_to_off_one_coupon':
        'Up to ₹{cap} off. One coupon per booking.',
    'web.offers.valid_till': 'Valid till {day}/{month}/{year}',
    'web.payment.address': 'Address',
    'web.payment.back_to_my_bookings': 'Back to My Bookings',
    'web.payment.connecting_to_payment_gateway':
        'Connecting to payment gateway...',
    'web.payment.copied_to_clipboard': 'Copied to clipboard!',
    'web.payment.cost_breakdown': 'Cost Breakdown',
    'web.payment.desktop_any_app': 'Desktop / Any App',
    'web.payment.discount_applied': 'Discount Applied',
    'web.payment.express_fee': 'Express fee',
    'web.payment.extra_work': 'Extra work',
    'web.payment.inclusive_of_all_applicable_taxes':
        'Inclusive of all applicable taxes',
    'web.payment.instant_gateway': 'Instant Gateway',
    'web.payment.invoice_checkout': 'Review and pay',
    'web.payment.paid': 'PAID',
    'web.payment.pay_amount': 'Pay ₹{amount}',
    'web.payment.pay_now': 'Pay Now',
    'web.payment.payment_gateway_encountered_a_network':
        'Payment gateway encountered a network timeout. Please retry safely.',
    'web.payment.payment_receipt': 'Payment Receipt',
    'web.payment.payment_verification_was_declined_please':
        'Payment verification was declined. Please check your account and retry.',
    'web.payment.retry_payment': 'Retry Payment',
    'web.payment.secured_with_256_bit_ssl':
        'Secured with 256-bit SSL encryption. Verified payment processing.',
    'web.payment.select_payment_method': 'Select Payment Method',
    'web.payment.service': 'Service',
    'web.payment.service_base_fee': 'Service Base Fee',
    'web.payment.taxes_gst': 'Taxes & GST',
    'web.payment.text': '₹{total}',
    'web.payment.total_amount': 'Total Amount',
    'web.payment.transaction_id': 'Transaction ID',
    'web.payment.upi_card_netbanking': 'UPI, Card, NetBanking',
    'web.payment.upi_qr': 'UPI QR',
    'web.payment.verifying_with_server': 'Verifying with server...',
    'web.payment.view_receipt': 'View receipt',
    'web.profile.account_support': 'Account & Support',
    'web.profile.add_address': 'Add Address',
    'web.profile.could_not_remove_the_address':
        'Could not remove the address. Please try again.',
    'web.profile.customer_profile_settings': 'Customer Profile & Settings',
    'web.profile.delete_account': 'Delete account',
    'web.profile.delete_account_warning':
        'This deletes your account at once and removes your name, phone, email, addresses, photos and chats. Payment records are kept without your details. It cannot be undone, and is refused while a booking is active or a payment or refund is pending.',
    'web.profile.delete_my_account': 'Delete my account',
    'web.profile.delete_your_account': 'Delete your account?',
    'web.profile.edit_address': 'Edit address',
    'web.profile.edit_personal_info': 'Edit Personal Info',
    'web.profile.edit_prefs': 'Edit Prefs',
    'web.profile.faqs_refunds_and_support_tickets':
        'FAQs, refunds and support tickets',
    'web.profile.fixkaro_customer': 'FixKaro Customer',
    'web.profile.help_customer_support': 'Help & Customer Support',
    'web.profile.invite_friends_and_earn_rewards':
        'Invite friends and earn rewards',
    'web.profile.keep': 'Keep',
    'web.profile.keep_account': 'Keep account',
    'web.profile.live_service_updates_booking_alerts':
        'Live service updates & booking alerts',
    'web.profile.log_in_now': 'Log In Now',
    'web.profile.log_in_to_manage_your': 'Log In to Manage Your Account',
    'web.profile.log_out': 'Log Out',
    'web.profile.logged_out_of_fixkaro_customer':
        'Logged out of FixKaro Customer Web.',
    'web.profile.member_since': 'Member since {year}',
    'web.profile.no_saved_addresses_yet_add':
        'No saved addresses yet. Add one for faster booking.',
    'web.profile.notifs_off': 'Notifs OFF',
    'web.profile.notifs_on': 'Notifs ON',
    'web.profile.phone_not_set': 'Phone not set',
    'web.profile.push_notifications': 'Push Notifications',
    'web.profile.refer_earn_rewards': 'Refer & Earn Rewards',
    'web.profile.remove': 'Remove',
    'web.profile.remove_address': 'Remove address',
    'web.profile.remove_this_address': 'Remove this address?',
    'web.profile.save_addresses_manage_repair_preferences':
        'Save addresses, manage repair preferences, and view your account details.',
    'web.profile.save_preferences': 'Save Preferences',
    'web.profile.service_city': 'Service City',
    'web.profile.services_bookmarked_for_later':
        '{savedIdsCount} services bookmarked for later',
    'web.profile.your_email_com': 'your@email.com',
    'web.profile.your_full_name': 'Your full name',
    'web.rating.0': '{selectedRating}.0',
    'web.rating.1_0_unsatisfactory_experience':
        '⭐ 1.0 — Unsatisfactory experience',
    'web.rating.2_0_below_expectations': '⭐ 2.0 — Below expectations',
    'web.rating.3_0_average_could_be': '⭐ 3.0 — Average, could be improved',
    'web.rating.4_0_good_satisfied_with':
        '⭐ 4.0 — Good, satisfied with the repair',
    'web.rating.5_0_excellent_exceeded_expectations':
        '⭐ 5.0 — Excellent, exceeded expectations!',
    'web.rating.add_photo': 'Add Photo',
    'web.rating.an_error_occurred_while_submitting':
        'An error occurred while submitting your review. Please try again.',
    'web.rating.attach_photos_optional': 'Attach Photos (Optional)',
    'web.rating.could_not_attach_photo_please':
        'Could not attach photo. Please try again.',
    'web.rating.could_not_record_review_for':
        'Could not record review for this booking. Please try again.',
    'web.rating.maximum_3_photos_allowed': 'Maximum 3 photos allowed.',
    'web.rating.please_select_a_star_rating': 'Please select a star rating.',
    'web.rating.rate_your_service': 'Rate Your Service',
    'web.rating.share_your_repair_experience':
        'Share your repair experience...',
    'web.rating.specialist': 'Specialist: {workerName}',
    'web.rating.submit_rating_review': 'Submit Rating & Review',
    'web.rating.tap_a_star_to_rate': 'Tap a star to rate your specialist',
    'web.rating.thank_you_your_rating_and':
        'Thank you! Your rating and review have been submitted.',
    'web.rating.what_went_well': 'What went well?',
    'web.rating.your_feedback_optional': 'Your Feedback (Optional)',
    'web.saved_services.book': 'Book',
    'web.saved_services.bookmark_repairs_and_services_to':
        'Bookmark repairs and services to easily find and book them later.',
    'web.saved_services.no_saved_services_yet': 'No saved services yet',
    'web.saved_services.remove_from_saved': 'Remove from Saved',
    'web.saved_services.text': '{duration} • {price}',
    'web.service_appliance_graphic.60_c': '60°C',
    'web.shell.404_page_not_found': '404 - Page Not Found',
    'web.shell.back_to_home': 'Back to Home',
    'web.shell.customer_chat': 'Customer Chat',
    'web.shell.fixkaro_404_page_not_found': 'FixKaro - 404 Page Not Found',
    'web.shell.fixkaro_all_services_repairs':
        'FixKaro - All Services & Repairs',
    'web.shell.fixkaro_home_services_at_your':
        'FixKaro - Home Services at Your Doorstep',
    'web.shell.fixkaro_live_tracking': 'FixKaro - Live Tracking',
    'web.shell.fixkaro_my_bookings': 'FixKaro - My Bookings',
    'web.shell.fixkaro_profile_settings': 'FixKaro - Profile & Settings',
    'web.shell.fixkaro_support_chat': 'FixKaro - Support Chat',
    'web.shell.my_bookings': 'My Bookings',
    'web.shell.offers_coupons': 'Offers & Coupons',
    'web.shell.profile_settings': 'Profile & Settings',
    'web.shell.service_catalog': 'Service Catalog',
    'web.shell.the_page_you_are_looking':
        'The page you are looking for does not exist or has been moved.',
    'web.support.accepted_payment_modes_upi_cards':
        'Accepted payment modes: UPI, Cards, NetBanking, COD',
    'web.support.booking_slot_issues': 'Booking & Slot Issues',
    'web.support.brief_summary_of_the_issue': 'Brief summary of the issue',
    'web.support.cancellation_policy_instant_refund_credit':
        'Cancellation policy & instant refund credit timelines',
    'web.support.changing_service_address_after_booking':
        'Changing service address after booking creation',
    'web.support.close': 'Close',
    'web.support.describe_what_happened_and_how':
        'Describe what happened and how we can assist...',
    'web.support.detailed_description': 'Detailed Description',
    'web.support.double_debit_upi_pending_status':
        'Double debit, UPI pending status, invoice receipts, or refund tracking',
    'web.support.fixkaro_30_day_rework_guarantee':
        'FixKaro 30-Day Rework Guarantee details',
    'web.support.help_customer_support': 'Help & Customer Support',
    'web.support.help_faqs': 'Help FAQs',
    'web.support.how_to_claim_free_rework':
        'How to claim free rework if repair issue recurs',
    'web.support.how_to_download_official_gst':
        'How to download official GST service invoice',
    'web.support.how_to_reschedule_a_booking':
        'How to reschedule a booking before technician arrival',
    'web.support.issue_category': 'Issue Category',
    'web.support.link_booking_optional': 'Link Booking (Optional)',
    'web.support.money_debited_but_booking_status':
        'Money debited but booking status shows unpaid',
    'web.support.my_tickets': 'My Tickets',
    'web.support.no_support_tickets_filed_yet': 'No support tickets filed yet',
    'web.support.none_general_inquiry': 'None / General Inquiry',
    'web.support.payments_refunds': 'Payments & Refunds',
    'web.support.please_enter_a_ticket_subject':
        'Please enter a ticket subject and description.',
    'web.support.quality_30_day_warranty': 'Quality & 30-Day Warranty',
    'web.support.raise_ticket': 'Raise Ticket',
    'web.support.refund_timeframe_for_cancelled_bookings':
        'Refund timeframe for cancelled bookings (24-48 hrs)',
    'web.support.rescheduling_technician_delay_slot_changes':
        'Rescheduling, technician delay, slot changes, or cancellation queries',
    'web.support.resolution': 'Resolution: {resolutionNote}',
    'web.support.select_a_recent_booking': 'Select a recent booking',
    'web.support.select_an_issue_topic_below':
        'Select an issue topic below for instant resolution guidance or connect with our support desk.',
    'web.support.service_rework_request_part_replacement':
        'Service rework request, part replacement, or post-repair issues',
    'web.support.spare_parts_warranty_pricing_transparency':
        'Spare parts warranty & pricing transparency',
    'web.support.subject': 'Subject',
    'web.support.submit_support_ticket': 'Submit Support Ticket',
    'web.support.submitting_ticket': 'Submitting Ticket...',
    'web.support.support_ticket_submitted_successfully_check':
        'Support ticket submitted successfully! Check My Tickets tab.',
    'web.support.talk_to_us': 'Talk to us',
    'web.support.text': '{name} (#{bId})',
    'web.support.use_the_raise_ticket_tab':
        'Use the "Raise Ticket" tab if you need assistance with an order.',
    'web.support.what_to_do_if_technician':
        'What to do if technician is running late beyond slot',
    'web.support.your_ticket_was_not_sent':
        'Your ticket was not sent. Please try again.',
    'web.tracking.active_diagnostic_and_service_underway':
        'Active diagnostic and service underway.',
    'web.tracking.assigned': '{name} assigned',
    'web.tracking.booking': 'Booking {displayReference}',
    'web.tracking.booking_cancelled': 'Booking Cancelled',
    'web.tracking.booking_placed': 'Booking Placed',
    'web.tracking.chat_with_specialist': 'Chat with Specialist',
    'web.tracking.completion_pin': 'Completion PIN',
    'web.tracking.confirm': 'Confirm',
    'web.tracking.confirm_cash_payment': 'Confirm Cash Payment',
    'web.tracking.confirm_cash_payment_of_paid':
        'Confirm cash payment of ₹{totalPrice} paid to specialist?',
    'web.tracking.confirm_completion_rate': 'Confirm Completion & Rate',
    'web.tracking.confirm_entry_start_service': 'Confirm Entry & Start Service',
    'web.tracking.connecting_to_live_location':
        'Connecting to live location...',
    'web.tracking.could_not_refresh_status_check':
        'Could not refresh status. Check your connection.',
    'web.tracking.diagnostic_active_repair_underway':
        'Diagnostic & active repair underway',
    'web.tracking.doorstep_arrival_repair': 'Doorstep Arrival & Repair',
    'web.tracking.establishing_gps_connection_with_your':
        'Establishing GPS connection with your specialist',
    'web.tracking.estimated_arrival_minutes':
        'Estimated arrival: ~{eta} minutes',
    'web.tracking.fixkaro_help_safety': 'FixKaro Help & Safety',
    'web.tracking.id_verified': 'ID verified',
    'web.tracking.is_currently_offline': '{workerName} is currently offline',
    'web.tracking.job_completed': 'Job Completed',
    'web.tracking.live_gps_tracking': 'Live GPS Tracking',
    'web.tracking.live_location_not_available': 'Live location not available',
    'web.tracking.live_service_tracking': 'Live Service Tracking',
    'web.tracking.live_updated_s_ago': 'Live • Updated {freshnessSecs}s ago',
    'web.tracking.location_will_resume_when_specialist':
        'Location will resume when specialist is back online',
    'web.tracking.matching_specialist': 'Matching specialist',
    'web.tracking.matching_your_specialist': 'Matching Your Specialist...',
    'web.tracking.no_active_service_in_progress':
        'No Active Service in Progress',
    'web.tracking.on_the_way': 'On The Way',
    'web.tracking.open_chat': 'Open Chat',
    'web.tracking.open_in_google_maps': 'Open in Google Maps',
    'web.tracking.order_confirmed_on_backend': 'Order confirmed on backend',
    'web.tracking.pay_online': 'Pay ₹{totalPrice} online',
    'web.tracking.professional': 'Professional',
    'web.tracking.quality_check_invoice_generated':
        'Quality check & invoice generated',
    'web.tracking.refresh_status': 'Refresh Status',
    'web.tracking.repair_in_progress': 'Repair In Progress',
    'web.tracking.safety': 'Safety',
    'web.tracking.service_address': 'Service address: {fullAddress}',
    'web.tracking.service_completed': 'Service Completed',
    'web.tracking.service_execution': 'Service execution',
    'web.tracking.service_marked_completed_thank_you':
        'Service marked completed! Thank you.',
    'web.tracking.service_started_specialist_is_now':
        'Service started! Specialist is now executing the repair.',
    'web.tracking.service_verification_codes': 'Service Verification Codes',
    'web.tracking.settle_with_cash': 'Settle with Cash',
    'web.tracking.share_after_work_is_done': 'Share after work is done',
    'web.tracking.share_with_pro_on_arrival': 'Share with pro on arrival',
    'web.tracking.specialist': 'Specialist',
    'web.tracking.specialist_arrived_at_doorstep':
        'Specialist Arrived at Doorstep',
    'web.tracking.specialist_arrived_at_location':
        'Specialist arrived at location',
    'web.tracking.specialist_assigned': 'Specialist Assigned',
    'web.tracking.specialist_is_on_the_way': 'Specialist is On The Way',
    'web.tracking.specialist_location_will_appear_here':
        'Specialist location will appear here once en route',
    'web.tracking.start_service_otp': 'Start Service OTP',
    'web.tracking.technician_is_en_route_to':
        'Technician is en route to address',
    'web.tracking.technician_is_waiting_at_your':
        'Technician is waiting at your doorstep/gate.',
    'web.tracking.view_booking_invoice_details':
        'View Booking & Invoice Details',
    'web.tracking.view_receipt': 'View receipt',
    'web.tracking.we_are_finding_your_professional':
        'We are finding your professional',
    'web.tracking.you_do_not_have_any':
        'You do not have any live bookings currently en route or in progress.',
    'web.tracking.your_professional_is_on_the':
        'Your professional is on the way.',
    'web.tracking.your_specialist_is_assigned': 'Your Specialist is Assigned',
    'web.booking_details.complaint_not_sent': 'Your complaint was not sent. Check your internet and try again.',
  },
  'hi': {
    'web.booking_details.cancelled_refund_failed':
        'बुकिंग रद्द हो गई, लेकिन आपका रिफंड नहीं भेजा जा सका। रिफंड के लिए कृपया सपोर्ट से संपर्क करें।',
    'web.booking_details.cancelled_refund_confirming':
        'बुकिंग रद्द हो गई। आपका रिफंड बैंक से कन्फर्म हो रहा है; आपको कुछ करने की ज़रूरत नहीं है।',
    'web.booking.youpi_done': 'मैंने भुगतान कर दिया',
    'web.booking.youpi_open_upi': 'UPI भुगतान खोलें',
    'web.booking.youpi_pay_body': 'ठीक {amount} भेजें, पैसे समेत, ताकि हम आपका भुगतान पहचान सकें। भुगतान मिलते ही आपकी बुकिंग पक्की हो जाएगी।',
    'web.booking.youpi_pay_title': '{amount} UPI से भुगतान करें',
    'web.booking.youpi_pay_cash': 'इसकी जगह नकद दें',
    'web.booking.youpi_cash_failed': 'आपकी बुकिंग सेव है, पर नकद में नहीं बदल सकी। {reason}',
    'web.booking.youpi_unavailable': 'UPI अभी उपलब्ध नहीं है',
    'web.booking.youpi_disclosure': 'UPI पायलट: आप अपने UPI ऐप से हमारी UPI ID {vpa} पर भुगतान करते हैं। पुष्टि में {minutes} मिनट तक लग सकते हैं, बैंक का संदेश देर से आए तो और भी। रिफ़ंड अपने आप नहीं होता, हमारी टीम खुद भेजती है। UPI की सीमा प्रति बुकिंग {cap} है। आप इसकी जगह नकद भी दे सकते हैं।',
    'web.booking.upi_sandbox': 'UPI (पायलट)',
    'web.booking.pincode_hint': 'जैसे 474001',
    'web.cart.saved': 'सेव हो गया',
    'web.booking.confirming': 'पुष्टि हो रही है...',
    'web.booking.express_duration': '30-45 मिनट (एक्सप्रेस प्राथमिकता)',
    'web.support.cat_other': 'सेवा की दूसरी समस्या',
    'web.support.cat_warranty': '30 दिन की वारंटी और दोबारा काम का दावा',
    'web.support.cat_payment': 'भुगतान, रिफंड और बिल',
    'web.support.cat_delay': 'प्रोफ़ेशनल की देरी / नहीं आए',
    'web.support.cat_booking': 'बुकिंग और समय',
    'web.booking_details.issue_other': 'दूसरा',
    'web.booking_details.issue_wrong': 'गलत सेवा',
    'web.booking_details.issue_incomplete': 'काम अधूरा है',
    'web.booking_details.issue_damaged': 'सामान खराब हुआ',
    'web.booking_details.issue_misconduct': 'प्रोफ़ेशनल का बुरा व्यवहार',
    'web.booking_details.issue_quality': 'खराब गुणवत्ता',
    'web.booking_details.reason_other': 'दूसरा कारण',
    'web.booking_details.reason_fee': 'सेवा शुल्क उम्मीद से ज़्यादा है',
    'web.booking_details.reason_alternative': 'मरम्मत का दूसरा तरीका मिल गया',
    'web.booking_details.reason_delayed': 'प्रोफ़ेशनल देर से आए / समय सही नहीं',
    'web.booking_details.reason_mistake': 'गलती से बुक हो गया',
    'web.booking_details.reason_plans': 'योजना बदल गई / समय बदलना है',
    'web.rating.tag_pricing': 'साफ़ कीमत',
    'web.rating.tag_value': 'पैसा वसूल',
    'web.rating.tag_fast': 'तेज़ मरम्मत',
    'web.rating.tag_polite': 'विनम्र प्रोफ़ेशनल',
    'web.rating.tag_clean_work': 'साफ़ काम',
    'web.rating.tag_on_time': 'समय पर',
    'web.catalog.all_services': 'सभी सेवाएं',
    'web.address.10_digit_mobile_number_for':
        'डिलीवरी/सेवा अपडेट के लिए 10 अंकों का मोबाइल नंबर',
    'web.address.6_digits': '6 अंक',
    'web.address.add_new_service_address': 'नया सेवा पता जोड़ें',
    'web.address.address_label': 'पते का नाम',
    'web.address.alternate_contact_number_optional':
        'दूसरा संपर्क नंबर (वैकल्पिक)',
    'web.address.are_you_sure_you_want':
        'क्या आप "{title}" को अपने सेव किए गए पतों से हटाना चाहते हैं?',
    'web.address.area_locality': 'इलाका / मोहल्ला *',
    'web.address.building_society': 'बिल्डिंग / सोसाइटी',
    'web.address.city': 'शहर *',
    'web.address.custom_label': 'अपनी पसंद का नाम',
    'web.address.delete': 'हटाएं',
    'web.address.delete_address': 'पता हटाएं',
    'web.address.e_g_402_block_b': 'जैसे 402, ब्लॉक B',
    'web.address.e_g_connaught_place_indirapuram': 'जैसे सिटी सेंटर, थाटीपुर',
    'web.address.e_g_delhi': 'जैसे ग्वालियर',
    'web.address.e_g_main_ring_road': 'जैसे झांसी रोड, सेक्टर 5',
    'web.address.e_g_near_metro_gate': 'जैसे मेट्रो गेट 2 के पास',
    'web.address.e_g_sunshine_heights': 'जैसे सनशाइन हाइट्स',
    'web.address.e_g_vacation_home_sister': 'जैसे गांव का घर, बहन का फ्लैट',
    'web.address.edit_saved_address': 'सेव किया पता बदलें',
    'web.address.failed_to_delete_address_please':
        'पता नहीं हट पाया। कृपया दोबारा कोशिश करें।',
    'web.address.failed_to_save_address_to':
        'पता सर्वर पर सेव नहीं हो पाया। कृपया इंटरनेट जांचें और दोबारा कोशिश करें।',
    'web.address.flat_house_no': 'फ्लैट / मकान नंबर *',
    'web.address.landmark_optional': 'लैंडमार्क (वैकल्पिक)',
    'web.address.pin_code': 'PIN कोड *',
    'web.address.pin_code_is_not_serviceable':
        'इस PIN कोड पर अभी सेवा उपलब्ध नहीं है।',
    'web.address.please_enter_a_name_for': 'इस पते के लिए कोई नाम डालें',
    'web.address.please_enter_a_valid_6': 'कृपया 6 अंकों का सही PIN कोड डालें।',
    'web.address.please_enter_street_name_or':
        'कृपया गली का नाम या सेक्टर डालें',
    'web.address.please_sign_in_with_your':
        'अपना पता सेव करने के लिए कृपया मोबाइल नंबर से साइन इन करें।',
    'web.address.pre_select_this_address_for':
        '1-क्लिक चेकआउट के लिए यह पता पहले से चुनें',
    'web.address.required': 'ज़रूरी',
    'web.address.set_as_default_service_address': 'डिफ़ॉल्ट सेवा पता बनाएं',
    'web.address.state': 'राज्य *',
    'web.address.street_road_sector': 'गली / रोड / सेक्टर *',
    'web.address.update_address': 'पता अपडेट करें',
    'web.address.where_should_our_verified_professional':
        'हमारा जांचा-परखा प्रोफेशनल कहां पहुंचे?',
    'web.auth.6_digit_otp_code': '6 अंकों का OTP कोड',
    'web.auth.6_digit_otp_dispatched_to':
        '6 अंकों का OTP {phone} पर भेज दिया गया है।',
    'web.auth.by_continuing_you_agree_to':
        'FixKaro के सेवा की शर्तों और गोपनीयता नीति से आप सहमत हैं।',
    'web.auth.continue_with_phone': 'फ़ोन से आगे बढ़ें',
    'web.auth.customer_login': 'कस्टमर लॉगिन',
    'web.auth.invalid_or_expired_otp_code':
        'OTP गलत है या पुराना हो गया है। कृपया जांचकर दोबारा कोशिश करें।',
    'web.auth.mobile_phone_number': 'मोबाइल नंबर',
    'web.auth.network_timeout_during_verification_please':
        'वेरिफिकेशन के दौरान नेटवर्क टाइमआउट हुआ। कृपया दोबारा कोशिश करें।',
    'web.auth.please_enter_a_valid_6': 'कृपया 6 अंकों का सही OTP डालें।',
    'web.auth.please_enter_your_mobile_number': 'कृपया अपना मोबाइल नंबर डालें।',
    'web.auth.resend_otp': 'OTP दोबारा भेजें',
    'web.auth.secure_otp_authentication': 'सुरक्षित OTP से पहचान',
    'web.auth.send_otp': 'OTP भेजें',
    'web.auth.too_many_attempts_please_wait':
        'इस ऑर्डर पर बहुत ज़्यादा कोशिशें हुईं। कृपया एक मिनट रुककर दोबारा कोशिश करें।',
    'web.auth.unable_to_send_otp_please':
        'OTP नहीं भेजा जा सका। कृपया इंटरनेट जांचें और दोबारा कोशिश करें।',
    'web.auth.verify_log_in': 'वेरिफाई करें और लॉग इन करें',
    'web.booking.1_select_service_tier': '1. सेवा का प्रकार चुनें',
    'web.booking.2_service_address': '2. सेवा का पता',
    'web.booking.30_day_service_warranty': '30 दिन की सेवा वारंटी',
    'web.booking.30_day_warranty': '30 दिन की वारंटी',
    'web.booking.3_select_date_time_slot': '3. तारीख और समय चुनें',
    'web.booking.4_booking_review_quote': '4. बुकिंग समीक्षा और कोट',
    'web.booking.address': 'पता',
    'web.booking.address_options': 'पते के विकल्प',
    'web.booking.apply': 'लगाएं',
    'web.booking.are_you_sure_you_want':
        'क्या आप "{title}" को सेव किए गए पतों से हटाना चाहते हैं?',
    'web.booking.back': 'वापस',
    'web.booking.background_checked_trained_professional':
        'जांचा-परखा, प्रशिक्षित प्रोफेशनल।',
    'web.booking.base_service_price': 'बेसिक सेवा कीमत',
    'web.booking.book_a_repair': 'रिपेयर बुक करें',
    'web.booking.booking_confirmed': 'बुकिंग कन्फर्म हो गई!',
    'web.booking.booking_creation_failed_please_check':
        'बुकिंग नहीं हो पाई। कृपया इंटरनेट जांचें और दोबारा कोशिश करें।',
    'web.booking.booking_for_family_member_or':
        'परिवार के सदस्य या दोस्त के लिए बुकिंग',
    'web.booking.booking_id_copied_to_clipboard':
        'बुकिंग ID क्लिपबोर्ड पर कॉपी हो गई!',
    'web.booking.card': 'कार्ड',
    'web.booking.change': 'बदलें',
    'web.booking.confirm_request_specialist': 'कन्फर्म करें और विशेषज्ञ बुलाएं',
    'web.booking.confirmed': 'कन्फर्म',
    'web.booking.could_not_check_this_pin':
        'यह PIN कोड जांचा नहीं जा सका। कृपया दोबारा कोशिश करें।',
    'web.booking.could_not_get_the_price':
        'कीमत नहीं मिल पाई। कृपया इंटरनेट जांचें।',
    'web.booking.could_not_get_the_price_2':
        'कीमत नहीं मिल पाई। कृपया दोबारा कोशिश करें।',
    'web.booking.coupon': 'कूपन',
    'web.booking.coupon_applied': 'कूपन लगा: {appliedCoupon}',
    'web.booking.custom': 'अपनी पसंद का समय: {day}/{month}, {formattedTime}',
    'web.booking.custom_appointment_must_be_scheduled':
        'कस्टम अपॉइंटमेंट कम से कम 2 घंटे पहले तय करना होगा।',
    'web.booking.custom_slot': 'अपनी पसंद का समय',
    'web.booking.default': 'डिफ़ॉल्ट',
    'web.booking.delete': 'हटाएं',
    'web.booking.delete_address': 'पता हटाएं',
    'web.booking.e_g_12th_main_indiranagar': 'जैसे 12वीं मेन, गोला का मंदिर',
    'web.booking.e_g_flat_402_lotus': 'जैसे फ्लैट 402, लोटस हाइट्स',
    'web.booking.each': '₹{computeUnitPrice} प्रति नग',
    'web.booking.edit_address': 'पता बदलें',
    'web.booking.enter_coupon': 'कूपन डालें',
    'web.booking.express_fee': 'एक्सप्रेस शुल्क',
    'web.booking.express_if_chosen': 'एक्सप्रेस, अगर चुना हो',
    'web.booking.express_priority': 'एक्सप्रेस प्रायोरिटी',
    'web.booking.express_priority_dispatch_subject_to':
        'एक्सप्रेस प्रायोरिटी सेवा (उपलब्धता के अनुसार)',
    'web.booking.fixkaro_service_guarantee': 'FixKaro सेवा गारंटी',
    'web.booking.fixkaro_verified': 'FixKaro वेरिफाइड',
    'web.booking.fixkaro_verified_specialists_operate_in':
        'FixKaro के वेरिफाइड विशेषज्ञ आपके इलाके में सेवा देते हैं।',
    'web.booking.fixkaro_verified_technician': 'FixKaro वेरिफाइड तकनीशियन',
    'web.booking.flat_house_building': 'फ्लैट / मकान / बिल्डिंग',
    'web.booking.flexible_timing': 'लचीला समय',
    'web.booking.fri': 'शुक्र',
    'web.booking.from': '{price} से शुरू',
    'web.booking.grand_total': 'कुल योग',
    'web.booking.gst_18': 'GST ({gst}%)',
    'web.booking.including_all_taxes_and_fees': 'सभी टैक्स और शुल्क मिलाकर',
    'web.booking.message_me_before_arriving': 'पहुंचने से पहले मुझे मैसेज करें',
    'web.booking.mins': '{durationMinutes} मिनट',
    'web.booking.mobile_number_10_digits': 'मोबाइल नंबर (10 अंक)',
    'web.booking.mon': 'सोम',
    'web.booking.more': '{name} + {cartItemsCount} और',
    'web.booking.next_choose_address': 'अगला: पता चुनें',
    'web.booking.next_choose_date_time': 'अगला: तारीख और समय चुनें',
    'web.booking.next_review_summary': 'अगला: समरी देखें',
    'web.booking.not_satisfied_we_make_it':
        'अगर आप संतुष्ट नहीं हैं तो हम उसे ठीक करेंगे।',
    'web.booking.pay_on_completion': 'काम पूरा होने पर भुगतान',
    'web.booking.pay_via': 'भुगतान का तरीका:',
    'web.booking.payment': 'भुगतान',
    'web.booking.payment_failed': 'भुगतान नहीं हो पाया',
    'web.booking.payment_failed_you_can_retry':
        'भुगतान नहीं हो पाया। आप दोबारा कोशिश कर सकते हैं या काम पूरा होने पर भुगतान चुन सकते हैं।',
    'web.booking.pin_code': 'PIN कोड',
    'web.booking.pincode_auto_checks_coverage':
        'पिनकोड से सेवा क्षेत्र अपने आप जांचा जाता है',
    'web.booking.pincode_must_be_exactly_6':
        'पिनकोड ठीक 6 अंकों का होना चाहिए।',
    'web.booking.please_enter_a_valid_10':
        'कृपया पाने वाले का 10 अंकों का सही फ़ोन नंबर डालें।',
    'web.booking.please_enter_recipient_full_name':
        'कृपया पाने वाले का पूरा नाम डालें।',
    'web.booking.please_enter_your_6_digit':
        'कृपया अपना 6 अंकों का पिनकोड डालें।',
    'web.booking.please_enter_your_city': 'कृपया अपना शहर डालें।',
    'web.booking.please_enter_your_flat_house':
        'कृपया अपना फ्लैट/मकान नंबर और गली का पता डालें।',
    'web.booking.please_provide_complete_service_address':
        'सेवा के पते की पूरी जानकारी दें।',
    'web.booking.please_sign_in_with_your':
        'अपनी बुकिंग कन्फर्म करने के लिए कृपया मोबाइल नंबर से साइन इन करें।',
    'web.booking.please_specify_the_custom_relationship': 'कृपया रिश्ता बताएं।',
    'web.booking.previous_step': 'पिछला स्टेप',
    'web.booking.priority_dispatch_where_available_the':
        'प्रायोरिटी सेवा, जहां उपलब्ध हो। शुल्क कन्फर्म करने से पहले दिखाया जाता है।',
    'web.booking.promo_discount': 'प्रोमो छूट ({code})',
    'web.booking.qty': '{selectedOption} (मात्रा: {quantity})',
    'web.booking.quantity': 'मात्रा: ',
    'web.booking.recipient_name': 'पाने वाले का नाम *',
    'web.booking.regular_scheduled_repair_during_business':
        'सामान्य जांच के साथ कारोबारी समय में तय समय पर नियमित रिपेयर।',
    'web.booking.relationship': 'रिश्ता',
    'web.booking.remove_coupon': 'कूपन हटाएं',
    'web.booking.retry': 'दोबारा कोशिश करें',
    'web.booking.same_issue_recurs_within_30':
        '30 दिन में वही समस्या दोबारा आए? हम बिना अतिरिक्त शुल्क के दोबारा आएंगे।',
    'web.booking.sat': 'शनि',
    'web.booking.satisfaction_promise': 'संतुष्टि का वादा',
    'web.booking.schedule': 'समय',
    'web.booking.scheduled_slot': 'तय समय',
    'web.booking.select_preferred_appointment_date':
        'अपनी पसंद की अपॉइंटमेंट तारीख चुनें',
    'web.booking.select_preferred_appointment_time':
        'अपनी पसंद का अपॉइंटमेंट समय चुनें',
    'web.booking.service': 'सेवा',
    'web.booking.service_location': 'सेवा की लोकेशन',
    'web.booking.service_price': 'सेवा की कीमत',
    'web.booking.service_rate_card_pricing': 'सेवा रेट कार्ड और कीमतें',
    'web.booking.service_tier': 'सेवा और टियर',
    'web.booking.services_combined_booking':
        '{cartItemsCount} सेवाओं की एक साथ बुकिंग',
    'web.booking.set_as_default': 'डिफ़ॉल्ट बनाएं',
    'web.booking.sorry_this_pincode_is_currently':
        'माफ़ कीजिए, यह पिनकोड अभी हमारे सेवा क्षेत्र से बाहर है।',
    'web.booking.specify_relationship_e_g_brother': 'रिश्ता बताएं (जैसे भाई)',
    'web.booking.status': 'स्थिति',
    'web.booking.street_area_landmark': 'गली / इलाका / लैंडमार्क',
    'web.booking.summary_pay': 'समरी और भुगतान',
    'web.booking.sun': 'रवि',
    'web.booking.taxes_gst': 'टैक्स और GST',
    'web.booking.text': '{quantity}',
    'web.booking.text_2': '{formattedDate} • {timeSlot}',
    'web.booking.text_3': '₹{totalPrice} ({paymentMethod})',
    'web.booking.the_final_price_is_please':
        'अंतिम कीमत ₹{computePayableAmount} है। कृपया फिर से कन्फर्म करें।',
    'web.booking.thu': 'गुरु',
    'web.booking.tier': 'टियर',
    'web.booking.track_live_booking_status': 'बुकिंग की लाइव स्थिति ट्रैक करें',
    'web.booking.try_again': 'दोबारा कोशिश करें',
    'web.booking.tue': 'मंगल',
    'web.booking.unable_to_save_address_to':
        'पता सर्वर पर सेव नहीं हो पाया। कृपया इंटरनेट जांचें और दोबारा कोशिश करें।',
    'web.booking.use_standard_service': 'स्टैंडर्ड सेवा चुनें',
    'web.booking.verifying_service_eligibility_in_your':
        'आपके इलाके में सेवा उपलब्ध है या नहीं, यह जांचा जा रहा है...',
    'web.booking.view_available_offers': 'उपलब्ध ऑफर देखें',
    'web.booking.view_in_my_bookings': 'मेरी बुकिंग में देखें',
    'web.booking.view_receipt': 'रसीद देखें',
    'web.booking.wed': 'बुध',
    'web.booking.you_see_the_exact_price':
        'कन्फर्म करने से पहले आपको सही कीमत दिखती है।',
    'web.booking.your_service_request_has_been':
        'आपकी सेवा का अनुरोध हमारी डिस्पैच टीम को मिल गया है।',
    'web.booking_details.30_day_service_warranty': '30 दिन की सेवा वारंटी',
    'web.booking_details.are_you_sure_you_want':
        'क्या आप बुकिंग #{bookingId} रद्द करना चाहते हैं? तकनीशियन भेजे जाने से पहले रद्द करना मुफ्त है।',
    'web.booking_details.assigned_service_specialist':
        'असाइन किया गया सेवा विशेषज्ञ',
    'web.booking_details.background_checked_trained_professional':
        'जांचा-परखा, प्रशिक्षित प्रोफेशनल।',
    'web.booking_details.base_service_charge': 'बेसिक सेवा शुल्क',
    'web.booking_details.bill_details': 'बिल की जानकारी',
    'web.booking_details.book_again': 'दोबारा बुक करें',
    'web.booking_details.booking': 'बुकिंग {displayReference}',
    'web.booking_details.booking_cancelled_successfully':
        'बुकिंग सफलतापूर्वक रद्द हो गई।',
    'web.booking_details.booking_cancelled_your_refund_will':
        'बुकिंग रद्द हो गई। आपका रिफंड आपके पुराने भुगतान तरीके में वापस जाएगा।',
    'web.booking_details.booking_overview': 'बुकिंग का ब्योरा',
    'web.booking_details.booking_rescheduled_to':
        'बुकिंग {day}/{month} ({selectedSlot}) पर बदल दी गई',
    'web.booking_details.cancelled': 'बुकिंग रद्द कर दी गई।',
    'web.booking_details.cancelled_with_reason':
        'बुकिंग रद्द कर दी गई: {reason}',
    'web.booking_details.chat_with_specialist': 'विशेषज्ञ से चैट करें',
    'web.booking_details.checking_specialist_availability':
        'विशेषज्ञ की उपलब्धता देखी जा रही है...',
    'web.booking_details.choose_a_convenient_date_and':
        '#{bookingId} के लिए सुविधाजनक तारीख और समय चुनें। हमारे विशेषज्ञ का शेड्यूल उसी समय जांचा जाएगा।',
    'web.booking_details.complaint_filed': 'शिकायत दर्ज हो गई',
    'web.booking_details.confirm_cancellation': 'रद्द करना कन्फर्म करें',
    'web.booking_details.confirm_reschedule': 'रीशेड्यूल कन्फर्म करें',
    'web.booking_details.contact_support_if_you_have':
        'कोई भी चिंता हो तो सपोर्ट से संपर्क करें',
    'web.booking_details.could_not_cancel_the_booking':
        'बुकिंग रद्द नहीं हो पाई। कृपया दोबारा कोशिश करें।',
    'web.booking_details.describe_the_issue_in_detail':
        'समस्या विस्तार से बताएं...',
    'web.booking_details.doorstep_verification_pin':
        'दरवाज़े पर वेरिफिकेशन PIN',
    'web.booking_details.estimated_arrival_countdown':
        'पहुंचने का अनुमानित समय',
    'web.booking_details.express_fee': 'एक्सप्रेस शुल्क',
    'web.booking_details.extra_work': 'अतिरिक्त काम',
    'web.booking_details.failed_to_reschedule': 'रीशेड्यूल नहीं हो पाया: {e}',
    'web.booking_details.file_a_complaint_dispute': 'शिकायत / विवाद दर्ज करें',
    'web.booking_details.fixkaro_has_checked_this_professional':
        'FixKaro ने इस प्रोफेशनल के पहचान पत्र जांच लिए हैं',
    'web.booking_details.fixkaro_verified_technician':
        'FixKaro वेरिफाइड तकनीशियन',
    'web.booking_details.id_verified': 'ID वेरिफाइड',
    'web.booking_details.id_verified_by_fixkaro': 'FixKaro द्वारा ID वेरिफाइड',
    'web.booking_details.issue_type': 'समस्या का प्रकार',
    'web.booking_details.jobs_completed': '•  {completedJobs} काम पूरे किए',
    'web.booking_details.keep_booking': 'बुकिंग रखें',
    'web.booking_details.live_map': 'लाइव मैप →',
    'web.booking_details.live_tracking': 'लाइव ट्रैकिंग',
    'web.booking_details.net_amount': 'कुल राशि',
    'web.booking_details.new_on_fixkaro': 'FixKaro पर नए',
    'web.booking_details.not_satisfied_we_make_it':
        'अगर आप संतुष्ट नहीं हैं तो हम उसे ठीक करेंगे।',
    'web.booking_details.pay_invoice': 'अभी भुगतान करें',
    'web.booking_details.payment': 'भुगतान: {paymentStatus}',
    'web.booking_details.please_describe_the_cancellation_reason':
        'कृपया रद्द करने का कारण बताएं...',
    'web.booking_details.rate_repair': 'रिपेयर को रेट करें',
    'web.booking_details.rating': '{rating} रेटिंग',
    'web.booking_details.reason_for_cancellation': 'रद्द करने का कारण',
    'web.booking_details.report_an_issue': 'समस्या बताएं',
    'web.booking_details.reschedule': 'रीशेड्यूल करें',
    'web.booking_details.same_issue_within_30_days':
        '30 दिन में वही समस्या दोबारा आए? हम बिना अतिरिक्त शुल्क के दोबारा आएंगे।',
    'web.booking_details.satisfaction_promise': 'संतुष्टि का वादा',
    'web.booking_details.select_new_date': 'नई तारीख चुनें',
    'web.booking_details.share_this_4_digit_code':
        'पहुंचने पर विशेषज्ञ को यह 4 अंकों का कोड बताएं:',
    'web.booking_details.slot_conflict_detected_please_select':
        'स्लॉट में टकराव है। कृपया दूसरा स्लॉट चुनें।',
    'web.booking_details.slot_unavailable_due_to_schedule':
        'शेड्यूल में टकराव के कारण स्लॉट उपलब्ध नहीं है।',
    'web.booking_details.specialist_has_an_overlapping_booking':
        'इस स्लॉट में विशेषज्ञ की दूसरी बुकिंग है।',
    'web.booking_details.specialist_is_available_for_this':
        'विशेषज्ञ इस स्लॉट के लिए उपलब्ध हैं',
    'web.booking_details.specialist_profile': 'विशेषज्ञ की प्रोफाइल',
    'web.booking_details.submit_complaint': 'शिकायत भेजें',
    'web.booking_details.suggested_available_slots': 'उपलब्ध सुझाए गए स्लॉट:',
    'web.booking_details.taxes_gst': 'टैक्स और GST',
    'web.booking_details.technician_window_open': 'तकनीशियन विंडो खुली है',
    'web.booking_details.text': '₹{total}',
    'web.booking_details.text_2': '{day}/{month}/{year}',
    'web.booking_details.this_slot_was_just_booked':
        'यह स्लॉट अभी किसी दूसरे ग्राहक ने बुक कर लिया।',
    'web.booking_details.tomorrow': 'कल',
    'web.booking_details.trust_verification': 'भरोसा और वेरिफिकेशन',
    'web.booking_details.unable_to_confirm_reschedule_slot':
        'रीशेड्यूल कन्फर्म नहीं हो पाया। हो सकता है स्लॉट अब खाली न हो।',
    'web.booking_details.verification_in_progress': 'वेरिफिकेशन चल रहा है',
    'web.booking_details.view_receipt': 'रसीद देखें',
    'web.booking_details.visit_in_day': '{days} दिन में विज़िट ({timeSlot})',
    'web.booking_details.visit_in_days': '{days} दिन में विज़िट ({timeSlot})',
    'web.booking_details.visit_in_h_m_s':
        '{hours} घं {minutes} मि {seconds} से में विज़िट',
    'web.booking_details.visit_in_m_s': '{minutes} मि {seconds} से में विज़िट',
    'web.booking_details.warranty_guarantee': 'वारंटी और गारंटी',
    'web.booking_details.we_are_finding_your_professional':
        'हम आपके प्रोफेशनल को ढूंढ रहे हैं',
    'web.booking_details.you_were_not_charged': 'आपसे कोई पैसा नहीं लिया गया।',
    'web.booking_details.your_complaint_has_been_registered':
        'आपकी शिकायत दर्ज हो गई है। हमारी टीम इसे देखेगी।',
    'web.booking_details.your_refund_is_on_its':
        'आपका रिफंड आपके पुराने भुगतान तरीके में आ रहा है।',
    'web.booking_details.your_refund_was_sent_to':
        'आपका रिफंड आपके पुराने भुगतान तरीके में भेज दिया गया।',
    'web.booking_details.your_specialist_should_be_arriving':
        'आपके विशेषज्ञ अब पहुंचने ही वाले हैं!',
    'web.bottom_nav.chat': 'चैट',
    'web.bottom_nav.services': 'सेवाएं',
    'web.bottom_nav.tracking': 'ट्रैकिंग',
    'web.cart.add_note': 'नोट जोड़ें',
    'web.cart.any_special_instructions_for_this':
        'इस सेवा के लिए कोई खास निर्देश...',
    'web.cart.apply': 'लगाएं',
    'web.cart.book_services': '{activeItemsCount} सेवाएं बुक करें',
    'web.cart.browse_services': 'सेवाएं देखें',
    'web.cart.coupon': 'कूपन',
    'web.cart.coupon_applied': 'कूपन लगा: {appliedCoupon}',
    'web.cart.enter_coupon': 'कूपन डालें',
    'web.cart.estimated_total': 'अनुमानित कुल',
    'web.cart.explore_our_catalog_and_add':
        'हमारा कैटलॉग देखें और रिपेयर या मेंटेनेंस सेवाएं अपने कार्ट में जोड़ें।',
    'web.cart.item_selected_many': '{count} आइटम चुने गए',
    'web.cart.item_selected_one': '{count} आइटम चुना गया',
    'web.cart.items_subtotal': 'आइटम का सबटोटल',
    'web.cart.no_services_added': 'कोई सेवा नहीं जोड़ी गई',
    'web.cart.proceed_to_book': 'बुकिंग आगे बढ़ाएं',
    'web.cart.promo_discount': 'प्रोमो छूट ({code})',
    'web.cart.remove_coupon': 'कूपन हटाएं',
    'web.cart.save_for_later': 'बाद के लिए सेव करें',
    'web.cart.saved_for_later': 'बाद के लिए सेव',
    'web.cart.taxes_gst_18': 'टैक्स और GST ({gst}%)',
    'web.cart.text': '₹{totalAmount}',
    'web.cart.text_2': '₹{itemTotal}',
    'web.cart.view_available_offers': 'उपलब्ध ऑफर देखें',
    'web.cart.your_cart_is_empty': 'आपका कार्ट खाली है',
    'web.cart.your_service_cart': 'आपका सेवा कार्ट',
    'web.catalog.1_hour': '< 1 घंटा',
    'web.catalog.all_repair_services': 'सभी रिपेयर सेवाएं',
    'web.catalog.available': '{servicesCount} उपलब्ध',
    'web.catalog.book': 'बुक करें',
    'web.catalog.book_this_service': 'यह सेवा बुक करें',
    'web.catalog.fastest_service': 'सबसे तेज़ सेवा',
    'web.catalog.filters': 'फ़िल्टर:',
    'web.catalog.fixkaro_30_day_rework_guarantee':
        'FixKaro 30 दिन की रीवर्क गारंटी',
    'web.catalog.highest_rated': 'सबसे ऊंची रेटिंग',
    'web.catalog.most_popular': 'सबसे लोकप्रिय',
    'web.catalog.new': 'नया',
    'web.catalog.no_services_found_matching_your':
        'आपकी शर्तों से मेल खाती कोई सेवा नहीं मिली',
    'web.catalog.price_high_to_low': 'कीमत: ज़्यादा से कम',
    'web.catalog.price_low_to_high': 'कीमत: कम से ज़्यादा',
    'web.catalog.reset': 'रीसेट',
    'web.catalog.search_by_service_name_keywords':
        'सेवा के नाम, कीवर्ड या रिपेयर से खोजें...',
    'web.catalog.search_results': 'खोज के नतीजे',
    'web.catalog.service_catalog': 'सेवा कैटलॉग',
    'web.catalog.service_count_many': '{count} सेवाएं',
    'web.catalog.service_count_one': '{count} सेवा',
    'web.catalog.service_overview': 'सेवा का ब्योरा',
    'web.catalog.show_all_services': 'सभी सेवाएं दिखाएं',
    'web.catalog.total_estimate': 'कुल अनुमान',
    'web.catalog.trending': 'ट्रेंडिंग:',
    'web.catalog.try_resetting_filters_or_searching':
        'फ़िल्टर या दूसरा रिपेयर टाइप खोजकर देखें।',
    'web.catalog.under_1000': '₹1000 से कम',
    'web.catalog.under_500': '₹500 से कम',
    'web.catalog.verified_technicians_transparent_billing_and':
        'जांचे-परखे तकनीशियन, साफ बिलिंग और कोई छिपा शुल्क नहीं।',
    'web.chat.booking': 'बुकिंग {displayReference}',
    'web.chat.coordinate_instructions_or_arrival_details':
        '{workerName} के साथ निर्देश या पहुंचने की जानकारी तय करें।',
    'web.chat.flat_house_instructions': 'फ्लैट / मकान के बारे में निर्देश',
    'web.chat.i_am_at_home': 'मैं घर पर हूं',
    'web.chat.job_chat': 'जॉब चैट',
    'web.chat.message_failed_to_deliver_please':
        'मैसेज नहीं पहुंच पाया। कृपया इंटरनेट जांचें और दोबारा कोशिश करें।',
    'web.chat.network_error_while_sending_message':
        'मैसेज भेजते समय नेटवर्क की दिक्कत आई। कृपया दोबारा कोशिश करें।',
    'web.chat.no_messages_yet': 'अभी तक कोई मैसेज नहीं',
    'web.chat.please_message_when_you_arrive': 'कृपया पहुंचने पर मैसेज कर दें',
    'web.chat.please_ring_bell': 'कृपया घंटी बजा दें',
    'web.chat.refresh_chat': 'चैट रिफ्रेश करें',
    'web.chat.retry': 'दोबारा कोशिश करें',
    'web.chat.type_a_message_to_your': 'अपने विशेषज्ञ को मैसेज लिखें...',
    'web.chat.unable_to_load_chat_messages':
        'चैट मैसेज नहीं खुल पाए। दोबारा कोशिश करने के लिए छुएं।',
    'web.chat.what_is_your_current_eta': 'आपका अभी का ETA क्या है?',
    'web.home.60_min_express': '60 मिनट एक्सप्रेस',
    'web.home.60_min_express_dispatch': '60 मिनट एक्सप्रेस सेवा',
    'web.home.a_background_checked_uniformed_technician':
        'पूरी तरह जांचा-परखा, वर्दी में तकनीशियन असली पार्ट्स, औज़ार और लाइव GPS ट्रैकिंग के साथ आपके दरवाज़े पर पहुंचता है।',
    'web.home.are_spare_parts_included':
        'क्या स्पेयर पार्ट्स कीमत में शामिल हैं?',
    'web.home.book_express_repair': 'एक्सप्रेस रिपेयर बुक करें',
    'web.home.book_this_service': 'यह सेवा बुक करें',
    'web.home.book_trusted_electricians_plumbers_appliance':
        'कुछ ही मिनटों में भरोसेमंद इलेक्ट्रीशियन, प्लंबर, अप्लायंस तकनीशियन और कारपेंटर बुक करें। कीमत पहले से पता, ट्रैकिंग साफ।',
    'web.home.book_verified_repair_technicians_with':
        'पहले से तय कीमत और लाइव ट्रैकिंग के साथ जांचे-परखे रिपेयर तकनीशियन बुक करें।',
    'web.home.can_i_reschedule_or_cancel':
        'क्या मैं बुकिंग रीशेड्यूल या रद्द कर सकता हूं?',
    'web.home.cancellation_refund_policy': 'रद्द करने और रिफंड की नीति',
    'web.home.change': '• बदलें',
    'web.home.choose_what_you_need_help': 'बताइए, आपको किस काम में मदद चाहिए',
    'web.home.choose_your_location': 'अपनी लोकेशन चुनें',
    'web.home.choose_your_service_with_transparent':
        'साफ कीमत के साथ अपनी सेवा चुनें। अपनी पसंद की तारीख और समय चुनें, या 60 मिनट की एक्सप्रेस सेवा लें।',
    'web.home.clear_search': 'सर्च हटाएं',
    'web.home.everything_you_need_to_know':
        'हमारी सेवाओं, गारंटी और कीमतों के बारे में वह सब जो आपको जानना है',
    'web.home.exclusive_offers_coupons_available': 'खास ऑफर और कूपन उपलब्ध हैं',
    'web.home.expert_home_repairs_delivered_on':
        'एक्सपर्ट होम रिपेयर।\nजब चाहें, तब हाज़िर।',
    'web.home.explore_catalog': 'कैटलॉग देखें',
    'web.home.explore_service_categories': 'सेवा की श्रेणियां देखें',
    'web.home.express_dispatch_in_select_serviceable':
        '*एक्सप्रेस सेवा चुनिंदा सेवा क्षेत्रों में उपलब्ध है; समय विशेषज्ञ की उपलब्धता पर निर्भर करता है।',
    'web.home.frequently_asked_questions': 'अक्सर पूछे जाने वाले सवाल',
    'web.home.got_questions_we_ve_got': 'कोई सवाल है? हमारे पास जवाब हैं।',
    'web.home.help': 'मदद',
    'web.home.help_support': 'मदद और सहायता',
    'web.home.home_services_at_your_doorstep':
        'आपके दरवाज़े पर घरेलू सेवाएं, बुक करने से पहले पूरी कीमत के साथ।',
    'web.home.how_do_i_pay': 'मैं भुगतान कैसे करूं?',
    'web.home.how_fixkaro_works': 'FixKaro कैसे काम करता है',
    'web.home.inspect_the_completed_work_share':
        'पूरा काम जांचें, अपना 4 अंकों का पूरा होने का PIN बताएं, UPI/कार्ड से सुरक्षित भुगतान करें और हमारी 30 दिन की गारंटी पाएं।',
    'web.home.is_there_a_warranty': 'क्या वारंटी मिलती है?',
    'web.home.legal': 'कानूनी',
    'web.home.most_popular_home_repairs': 'सबसे लोकप्रिय होम रिपेयर',
    'web.home.new': 'नया',
    'web.home.no_services_found': 'कोई सेवा नहीं मिली',
    'web.home.online_when_you_book_or':
        'बुकिंग के समय ऑनलाइन, या काम होने के बाद नकद में।',
    'web.home.pay_post_work_with_warranty': 'काम के बाद भुगतान, वारंटी के साथ',
    'web.home.priority_dispatch': 'प्रायोरिटी सेवा',
    'web.home.priority_dispatch_where_available':
        'प्रायोरिटी सेवा, जहां उपलब्ध हो',
    'web.home.privacy_policy': 'प्राइवेसी पॉलिसी',
    'web.home.save_up_to_flat_100':
        'अपनी बुकिंग पर ₹100-₹150 तक की सीधी छूट पाएं।',
    'web.home.search': 'खोजें',
    'web.home.search_fan_repair_leak_fix':
        '"पंखा रिपेयर", "लीकेज ठीक", "AC गैस" खोजें...',
    'web.home.search_results': 'खोज के नतीजे',
    'web.home.search_services': 'सेवाएं खोजें...',
    'web.home.see_the_full_price_before': 'बुक करने से पहले पूरी कीमत देखें',
    'web.home.select_service_slot': 'सेवा और स्लॉट चुनें',
    'web.home.service_location': 'सेवा का पता: {displayName} ({pincode})',
    'web.home.service_overview': 'सेवा का ब्योरा',
    'web.home.services': 'सेवाएं',
    'web.home.short_circuit_burst_pipe_water':
        'शॉर्ट सर्किट, फटी पाइप, पानी का पंप खराब या AC बंद? जांचे-परखे तकनीशियन तुरंत भेजने को तैयार।',
    'web.home.short_circuit_pipe_burst_water':
        'शॉर्ट सर्किट, पाइप फटना, पानी की मोटर खराब या AC बंद? प्रायोरिटी तकनीशियन तुरंत भेजा जाएगा।',
    'web.home.simple_3_step_process': 'आसान 3 स्टेप',
    'web.home.standard_estimate': 'स्टैंडर्ड अनुमान',
    'web.home.starting_from': 'शुरुआती कीमत',
    'web.home.step': 'स्टेप {step}',
    'web.home.stress_free_home_repairs_executed':
        'तनाव-मुक्त होम रिपेयर, भारत के बेहतरीन प्रमाणित तकनीशियनों द्वारा',
    'web.home.terms_conditions': 'नियम और शर्तें',
    'web.home.the_price_covers_the_service':
        'कीमत में बताई गई सेवा शामिल है। पार्ट्स या अतिरिक्त काम लगे तो आपको ऐप में कीमत दिखेगी, और आपकी मंज़ूरी के बिना कोई पैसा नहीं लिया जाएगा।',
    'web.home.urgent_breakdown_pro_at_doorstep':
        'अर्जेंट खराबी? 60 मिनट में प्रो आपके दरवाज़े पर',
    'web.home.urgent_breakdown_pro_at_your':
        'अर्जेंट खराबी? 60 मिनट से कम में प्रो आपके दरवाज़े पर',
    'web.home.verified_specialist_arrives': 'वेरिफाइड विशेषज्ञ आता है',
    'web.home.view_all': 'सभी देखें',
    'web.home.view_deals': 'डील देखें',
    'web.home.yes_from_my_bookings_free':
        'हां, My Bookings से, आपका प्रोफेशनल रास्ते में आने तक मुफ्त। उसके बाद रद्द करने का शुल्क लगता है, जो कन्फर्म करने से पहले आपको दिखता है।',
    'web.home.yes_if_the_same_problem':
        'हां। अगर वही समस्या 30 दिन के अंदर दोबारा आए, तो मेरी बुकिंग से मुफ्त दोबारा काम करवाएं।',
    'web.location.apply': 'लगाएं',
    'web.location.check': 'जांचें',
    'web.location.check_serviceability_by_pin_code':
        'PIN कोड से सेवा उपलब्धता जांचें',
    'web.location.could_not_check_this_pin':
        'यह PIN कोड जांचा नहीं जा सका। कृपया दोबारा कोशिश करें।',
    'web.location.could_not_detect_gps_location':
        'GPS लोकेशन अपने आप नहीं मिली। कृपया अपना PIN कोड डालें।',
    'web.location.current_active_location': 'अभी की चालू लोकेशन',
    'web.location.detecting_via_gps_browser':
        'GPS / ब्राउज़र से लोकेशन ढूंढ रहे हैं...',
    'web.location.enter_6_digit_pin_e': '6 अंकों का PIN डालें (जैसे 474001)',
    'web.location.good_news': 'खुशखबरी: हम {place} में सेवा देते हैं।',
    'web.location.name_with_pincode': '{name} ({pincode})',
    'web.location.no_pin_code_for_this': 'इस जगह का PIN कोड नहीं मिला',
    'web.location.please_enter_a_valid_6':
        'कृपया 6 अंकों का सही डाक PIN कोड डालें।',
    'web.location.select_service_location': 'सेवा की लोकेशन चुनें',
    'web.location.use_my_current_location': 'मेरी मौजूदा लोकेशन इस्तेमाल करें',
    'web.location.we_do_not_serve_this': 'हम इस PIN कोड पर अभी सेवा नहीं देते।',
    'web.main.fixkaro_is_currently_undergoing_scheduled':
        'FixKaro में अभी तय समय पर मेंटेनेंस का काम चल रहा है। कृपया थोड़ी देर बाद आएं।',
    'web.main.under_scheduled_maintenance': 'तय समय पर मेंटेनेंस जारी है',
    'web.my_bookings.active': '{activeBookingsCount} चालू',
    'web.my_bookings.active_2': 'चालू',
    'web.my_bookings.all_bookings': 'सभी बुकिंग',
    'web.my_bookings.book_a_service': 'सेवा बुक करें',
    'web.my_bookings.book_again': 'दोबारा बुक करें',
    'web.my_bookings.booking': 'बुकिंग {displayReference}',
    'web.my_bookings.booking_id_copied_to_clipboard':
        'बुकिंग ID क्लिपबोर्ड पर कॉपी हो गई!',
    'web.my_bookings.chat': 'चैट',
    'web.my_bookings.failed_to_sync_latest_bookings':
        'नई बुकिंग सर्वर से नहीं मिल पाईं।',
    'web.my_bookings.log_in_now': 'अभी लॉग इन करें',
    'web.my_bookings.log_in_to_view_your':
        'अपनी बुकिंग देखने के लिए लॉग इन करें',
    'web.my_bookings.matching_specialist': 'विशेषज्ञ ढूंढा जा रहा है...',
    'web.my_bookings.my_service_bookings': 'मेरी सेवा बुकिंग',
    'web.my_bookings.need_a_home_repair_browse':
        'घर में कोई रिपेयर करवानी है? हमारा कैटलॉग देखें और आज ही एक्सपर्ट बुक करें।',
    'web.my_bookings.no_bookings_in_this_tab': 'इस टैब में कोई बुकिंग नहीं है',
    'web.my_bookings.pay_now': 'अभी भुगतान करें',
    'web.my_bookings.rate_fix': 'रेट करें',
    'web.my_bookings.rated': '{rating} ★ रेटिंग',
    'web.my_bookings.receipt': 'रसीद',
    'web.my_bookings.specialist': 'विशेषज्ञ: {workerName}',
    'web.my_bookings.status': 'स्थिति: {steps}',
    'web.my_bookings.step_assigned': 'असाइन हुआ',
    'web.my_bookings.step_confirmed': 'कन्फर्म',
    'web.my_bookings.step_in_progress': 'काम जारी',
    'web.my_bookings.step_of': 'स्टेप {activeIdx} / {stepsCount}',
    'web.my_bookings.sync_latest_status': 'ताज़ा स्थिति लें',
    'web.my_bookings.text': '₹{totalPrice}',
    'web.my_bookings.track_active_repairs_view_booking':
        'चालू रिपेयर ट्रैक करें, बुकिंग की रसीद देखें और असाइन किए गए विशेषज्ञ से सीधे जुड़ें।',
    'web.my_bookings.track_live': 'लाइव ट्रैक करें',
    'web.my_bookings.track_live_progress_review_invoices':
        'लाइव प्रगति ट्रैक करें, इनवॉइस देखें और बुकिंग संभालें।',
    'web.my_bookings.upcoming': 'आने वाली',
    'web.navbar.admin_mode': 'एडमिन मोड',
    'web.navbar.administrator': 'एडमिन',
    'web.navbar.chat': 'चैट',
    'web.navbar.choose_your_location': 'अपनी लोकेशन चुनें',
    'web.navbar.customer': 'ग्राहक',
    'web.navbar.log_out': 'लॉग आउट',
    'web.navbar.logged_out_of_fixkaro_customer':
        'FixKaro कस्टमर वेब से लॉग आउट हो गए।',
    'web.navbar.my_bookings': 'मेरी बुकिंग',
    'web.navbar.offers_deals': 'ऑफर और डील',
    'web.navbar.service_location': 'सेवा का पता: {displayName} ({pincode})',
    'web.navbar.services': 'सेवाएं',
    'web.navbar.set_location': 'लोकेशन सेट करें',
    'web.notifications.clear_all': 'सभी हटाएं',
    'web.notifications.h_ago': '{inHours} घंटे पहले',
    'web.notifications.just_now': 'अभी',
    'web.notifications.m_ago': '{inMinutes} मिनट पहले',
    'web.notifications.mark_all_as_read': 'सभी को पढ़ा हुआ मानें',
    'web.notifications.no_notifications_yet': 'अभी तक कोई नोटिफिकेशन नहीं',
    'web.notifications.view_booking': 'बुकिंग #{bookingId} देखें →',
    'web.notifications.you_will_receive_live_updates':
        'यहां आपको अपनी सेवा बुकिंग के लाइव अपडेट मिलेंगे।',
    'web.offers.apply': 'लगाएं',
    'web.offers.apply_promo_codes_for_instant':
        'तुरंत बचत के लिए प्रोमो कोड लगाएं',
    'web.offers.copy_code': 'कोड कॉपी करें',
    'web.offers.coupon_code_copied_to_clipboard':
        'कूपन कोड {code} क्लिपबोर्ड पर कॉपी हो गया!',
    'web.offers.expiring_soon': 'जल्द खत्म हो रहे',
    'web.offers.for_you': 'आपके लिए',
    'web.offers.hide_t_c': 'T&C छिपाएं',
    'web.offers.min_order': 'कम से कम ऑर्डर ₹{minOrderAmount}',
    'web.offers.no_expiry_date': 'कोई समाप्ति तारीख नहीं',
    'web.offers.no_matching_offers_found': 'कोई मिलता हुआ ऑफर नहीं मिला',
    'web.offers.no_minimum_order': 'कोई न्यूनतम ऑर्डर नहीं',
    'web.offers.off': '{value}% छूट',
    'web.offers.off_2': '₹{value} छूट',
    'web.offers.offers_coupons_center': 'ऑफर और कूपन सेंटर',
    'web.offers.one_coupon_per_booking': 'हर बुकिंग पर एक ही कूपन चलेगा।',
    'web.offers.search_promo_code_or_offer': 'प्रोमो कोड या ऑफर खोजें...',
    'web.offers.text': '{minOrder} • {expiry}',
    'web.offers.up_to_off_one_coupon':
        '₹{cap} तक की छूट। हर बुकिंग पर एक ही कूपन।',
    'web.offers.valid_till': '{day}/{month}/{year} तक मान्य',
    'web.payment.address': 'पता',
    'web.payment.back_to_my_bookings': 'मेरी बुकिंग पर वापस जाएं',
    'web.payment.connecting_to_payment_gateway':
        'पेमेंट गेटवे से जुड़ रहे हैं...',
    'web.payment.copied_to_clipboard': 'क्लिपबोर्ड पर कॉपी हो गया!',
    'web.payment.cost_breakdown': 'खर्च का ब्योरा',
    'web.payment.desktop_any_app': 'डेस्कटॉप / कोई भी ऐप',
    'web.payment.discount_applied': 'छूट लगी',
    'web.payment.express_fee': 'एक्सप्रेस शुल्क',
    'web.payment.extra_work': 'अतिरिक्त काम',
    'web.payment.inclusive_of_all_applicable_taxes': 'सभी लागू टैक्स मिलाकर',
    'web.payment.instant_gateway': 'तुरंत गेटवे',
    'web.payment.invoice_checkout': 'जांचें और भुगतान करें',
    'web.payment.paid': 'भुगतान हो गया',
    'web.payment.pay_amount': '₹{amount} का भुगतान करें',
    'web.payment.pay_now': 'अभी भुगतान करें',
    'web.payment.payment_gateway_encountered_a_network':
        'पेमेंट गेटवे में नेटवर्क टाइमआउट हुआ। कृपया सुरक्षित तरीके से दोबारा कोशिश करें।',
    'web.payment.payment_receipt': 'भुगतान की रसीद',
    'web.payment.payment_verification_was_declined_please':
        'भुगतान की जांच नामंज़ूर हुई। कृपया अपना खाता देखें और दोबारा कोशिश करें।',
    'web.payment.retry_payment': 'भुगतान दोबारा करें',
    'web.payment.secured_with_256_bit_ssl':
        '256-बिट SSL एन्क्रिप्शन से सुरक्षित। जांचा-परखा भुगतान प्रोसेसिंग।',
    'web.payment.select_payment_method': 'भुगतान का तरीका चुनें',
    'web.payment.service': 'सेवा',
    'web.payment.service_base_fee': 'सेवा का बेसिक शुल्क',
    'web.payment.taxes_gst': 'टैक्स और GST',
    'web.payment.text': '₹{total}',
    'web.payment.total_amount': 'कुल राशि',
    'web.payment.transaction_id': 'ट्रांज़ैक्शन ID',
    'web.payment.upi_card_netbanking': 'UPI, कार्ड, नेटबैंकिंग',
    'web.payment.upi_qr': 'UPI QR',
    'web.payment.verifying_with_server': 'सर्वर से जांच हो रही है...',
    'web.payment.view_receipt': 'रसीद देखें',
    'web.profile.account_support': 'खाता और सहायता',
    'web.profile.add_address': 'पता जोड़ें',
    'web.profile.could_not_remove_the_address':
        'पता नहीं हट पाया। कृपया दोबारा कोशिश करें।',
    'web.profile.customer_profile_settings': 'कस्टमर प्रोफाइल और सेटिंग',
    'web.profile.delete_account': 'खाता हटाएं',
    'web.profile.delete_account_warning':
        'इससे आपका खाता तुरंत हट जाएगा और नाम, फ़ोन, ईमेल, पते, फ़ोटो और चैट मिटा दिए जाएंगे। भुगतान का रिकॉर्ड आपकी जानकारी के बिना रखा जाता है। यह वापस नहीं हो सकता, और चालू बुकिंग या बाकी भुगतान/रिफ़ंड होने पर नहीं हटेगा।',
    'web.profile.delete_my_account': 'मेरा खाता हटाएं',
    'web.profile.delete_your_account': 'अपना खाता हटाएं?',
    'web.profile.edit_address': 'पता बदलें',
    'web.profile.edit_personal_info': 'निजी जानकारी बदलें',
    'web.profile.edit_prefs': 'पसंद बदलें',
    'web.profile.faqs_refunds_and_support_tickets': 'FAQ, रिफंड और सपोर्ट टिकट',
    'web.profile.fixkaro_customer': 'FixKaro कस्टमर',
    'web.profile.help_customer_support': 'मदद और कस्टमर सपोर्ट',
    'web.profile.invite_friends_and_earn_rewards':
        'दोस्तों को बुलाएं और इनाम पाएं',
    'web.profile.keep': 'रखें',
    'web.profile.keep_account': 'खाता रखें',
    'web.profile.live_service_updates_booking_alerts':
        'सेवा के लाइव अपडेट और बुकिंग अलर्ट',
    'web.profile.log_in_now': 'अभी लॉग इन करें',
    'web.profile.log_in_to_manage_your': 'अपना खाता संभालने के लिए लॉग इन करें',
    'web.profile.log_out': 'लॉग आउट',
    'web.profile.logged_out_of_fixkaro_customer':
        'FixKaro कस्टमर वेब से लॉग आउट हो गए।',
    'web.profile.member_since': '{year} से सदस्य',
    'web.profile.no_saved_addresses_yet_add':
        'अभी कोई पता सेव नहीं है। जल्दी बुकिंग के लिए एक जोड़ें।',
    'web.profile.notifs_off': 'नोटिफ बंद',
    'web.profile.notifs_on': 'नोटिफ चालू',
    'web.profile.phone_not_set': 'फ़ोन नंबर नहीं डाला',
    'web.profile.push_notifications': 'पुश नोटिफिकेशन',
    'web.profile.refer_earn_rewards': 'रेफर करें और इनाम कमाएं',
    'web.profile.remove': 'हटाएं',
    'web.profile.remove_address': 'पता हटाएं',
    'web.profile.remove_this_address': 'यह पता हटाएं?',
    'web.profile.save_addresses_manage_repair_preferences':
        'पते सेव करें, रिपेयर की पसंद संभालें और अपने खाते की जानकारी देखें।',
    'web.profile.save_preferences': 'पसंद सेव करें',
    'web.profile.service_city': 'सेवा का शहर',
    'web.profile.services_bookmarked_for_later':
        '{savedIdsCount} सेवाएं बाद के लिए बुकमार्क हैं',
    'web.profile.your_email_com': 'aap@example.com',
    'web.profile.your_full_name': 'आपका पूरा नाम',
    'web.rating.0': '{selectedRating}.0',
    'web.rating.1_0_unsatisfactory_experience': '⭐ 1.0 — अनुभव अच्छा नहीं रहा',
    'web.rating.2_0_below_expectations': '⭐ 2.0 — उम्मीद से कम',
    'web.rating.3_0_average_could_be': '⭐ 3.0 — ठीक-ठाक, और बेहतर हो सकता था',
    'web.rating.4_0_good_satisfied_with': '⭐ 4.0 — अच्छा, रिपेयर से संतुष्ट',
    'web.rating.5_0_excellent_exceeded_expectations':
        '⭐ 5.0 — बहुत बढ़िया, उम्मीद से भी बेहतर!',
    'web.rating.add_photo': 'फोटो जोड़ें',
    'web.rating.an_error_occurred_while_submitting':
        'आपका रिव्यू भेजते समय कोई गड़बड़ हुई। कृपया दोबारा कोशिश करें।',
    'web.rating.attach_photos_optional': 'फोटो जोड़ें (वैकल्पिक)',
    'web.rating.could_not_attach_photo_please':
        'फोटो नहीं जुड़ पाई। कृपया दोबारा कोशिश करें।',
    'web.rating.could_not_record_review_for':
        'इस बुकिंग का रिव्यू सेव नहीं हो पाया। कृपया दोबारा कोशिश करें।',
    'web.rating.maximum_3_photos_allowed':
        'अधिकतम 3 फोटो ही जोड़ी जा सकती हैं।',
    'web.rating.please_select_a_star_rating': 'कृपया स्टार रेटिंग चुनें।',
    'web.rating.rate_your_service': 'अपनी सेवा को रेट करें',
    'web.rating.share_your_repair_experience': 'अपना रिपेयर का अनुभव बताएं...',
    'web.rating.specialist': 'विशेषज्ञ: {workerName}',
    'web.rating.submit_rating_review': 'रेटिंग और रिव्यू भेजें',
    'web.rating.tap_a_star_to_rate':
        'अपने विशेषज्ञ को रेट करने के लिए स्टार दबाएं',
    'web.rating.thank_you_your_rating_and':
        'धन्यवाद! आपकी रेटिंग और रिव्यू मिल गया है।',
    'web.rating.what_went_well': 'क्या अच्छा रहा?',
    'web.rating.your_feedback_optional': 'आपकी राय (वैकल्पिक)',
    'web.saved_services.book': 'बुक करें',
    'web.saved_services.bookmark_repairs_and_services_to':
        'रिपेयर और सेवाएं बुकमार्क करें, ताकि बाद में आसानी से मिलें और बुक हों।',
    'web.saved_services.no_saved_services_yet':
        'अभी तक कोई सेवा सेव नहीं की गई',
    'web.saved_services.remove_from_saved': 'सेव से हटाएं',
    'web.saved_services.text': '{duration} • {price}',
    'web.service_appliance_graphic.60_c': '60°C',
    'web.shell.404_page_not_found': '404 - पेज नहीं मिला',
    'web.shell.back_to_home': 'होम पर वापस जाएं',
    'web.shell.customer_chat': 'कस्टमर चैट',
    'web.shell.fixkaro_404_page_not_found': 'FixKaro - पेज नहीं मिला',
    'web.shell.fixkaro_all_services_repairs': 'FixKaro - सभी सेवाएं और रिपेयर',
    'web.shell.fixkaro_home_services_at_your':
        'FixKaro - आपके दरवाज़े पर घरेलू सेवाएं',
    'web.shell.fixkaro_live_tracking': 'FixKaro - लाइव ट्रैकिंग',
    'web.shell.fixkaro_my_bookings': 'FixKaro - मेरी बुकिंग',
    'web.shell.fixkaro_profile_settings': 'FixKaro - प्रोफाइल और सेटिंग',
    'web.shell.fixkaro_support_chat': 'FixKaro - सपोर्ट चैट',
    'web.shell.my_bookings': 'मेरी बुकिंग',
    'web.shell.offers_coupons': 'ऑफर और कूपन',
    'web.shell.profile_settings': 'प्रोफाइल और सेटिंग',
    'web.shell.service_catalog': 'सेवा कैटलॉग',
    'web.shell.the_page_you_are_looking':
        'आप जिस पेज को ढूंढ रहे हैं वह मौजूद नहीं है या हटा दिया गया है।',
    'web.support.accepted_payment_modes_upi_cards':
        'भुगतान के तरीके: UPI, कार्ड, नेटबैंकिंग, कैश ऑन डिलीवरी',
    'web.support.booking_slot_issues': 'बुकिंग और स्लॉट की समस्याएं',
    'web.support.brief_summary_of_the_issue': 'समस्या का छोटा सार',
    'web.support.cancellation_policy_instant_refund_credit':
        'रद्द करने की नीति और रिफंड कब तक आएगा',
    'web.support.changing_service_address_after_booking':
        'बुकिंग के बाद सेवा का पता बदलना',
    'web.support.close': 'बंद करें',
    'web.support.describe_what_happened_and_how':
        'बताइए कि क्या हुआ और हम कैसे मदद कर सकते हैं...',
    'web.support.detailed_description': 'पूरा विवरण',
    'web.support.double_debit_upi_pending_status':
        'डबल कटौती, UPI पेंडिंग, इनवॉइस रसीद या रिफंड की जानकारी',
    'web.support.fixkaro_30_day_rework_guarantee':
        'FixKaro की 30 दिन की रीवर्क गारंटी का ब्योरा',
    'web.support.help_customer_support': 'मदद और कस्टमर सपोर्ट',
    'web.support.help_faqs': 'मदद के सवाल-जवाब',
    'web.support.how_to_claim_free_rework':
        'रिपेयर की दिक्कत दोबारा आए तो मुफ्त रीवर्क कैसे लें',
    'web.support.how_to_download_official_gst':
        'GST वाला आधिकारिक सेवा इनवॉइस कैसे डाउनलोड करें',
    'web.support.how_to_reschedule_a_booking':
        'तकनीशियन के आने से पहले बुकिंग रीशेड्यूल कैसे करें',
    'web.support.issue_category': 'समस्या की श्रेणी',
    'web.support.link_booking_optional': 'बुकिंग जोड़ें (वैकल्पिक)',
    'web.support.money_debited_but_booking_status':
        'पैसे कट गए पर बुकिंग में भुगतान बाकी दिख रहा है',
    'web.support.my_tickets': 'मेरे टिकट',
    'web.support.no_support_tickets_filed_yet':
        'अभी तक कोई सपोर्ट टिकट नहीं बना',
    'web.support.none_general_inquiry': 'कोई नहीं / सामान्य पूछताछ',
    'web.support.payments_refunds': 'भुगतान और रिफंड',
    'web.support.please_enter_a_ticket_subject':
        'कृपया टिकट का विषय और विवरण भरें।',
    'web.support.quality_30_day_warranty': 'क्वालिटी और 30 दिन की वारंटी',
    'web.support.raise_ticket': 'टिकट बनाएं',
    'web.support.refund_timeframe_for_cancelled_bookings':
        'रद्द की गई बुकिंग का रिफंड कितने समय में आता है (24-48 घंटे)',
    'web.support.rescheduling_technician_delay_slot_changes':
        'रीशेड्यूल, तकनीशियन की देरी, स्लॉट बदलना या रद्द करने के सवाल',
    'web.support.resolution': 'समाधान: {resolutionNote}',
    'web.support.select_a_recent_booking': 'हाल की कोई बुकिंग चुनें',
    'web.support.select_an_issue_topic_below':
        'नीचे से समस्या का विषय चुनें और तुरंत हल पाएं, या हमारे सपोर्ट डेस्क से बात करें।',
    'web.support.service_rework_request_part_replacement':
        'सेवा दोबारा करवाना, पार्ट बदलना या रिपेयर के बाद की समस्याएं',
    'web.support.spare_parts_warranty_pricing_transparency':
        'स्पेयर पार्ट्स की वारंटी और कीमत में पारदर्शिता',
    'web.support.subject': 'विषय',
    'web.support.submit_support_ticket': 'सपोर्ट टिकट भेजें',
    'web.support.submitting_ticket': 'टिकट भेजा जा रहा है...',
    'web.support.support_ticket_submitted_successfully_check':
        'सपोर्ट टिकट भेज दिया गया! मेरे टिकट टैब में देखें।',
    'web.support.talk_to_us': 'हमसे बात करें',
    'web.support.text': '{name} (#{bId})',
    'web.support.use_the_raise_ticket_tab':
        'अपने ऑर्डर में मदद चाहिए तो "टिकट बनाएं" टैब इस्तेमाल करें।',
    'web.support.what_to_do_if_technician':
        'तकनीशियन स्लॉट के बाद भी देर करे तो क्या करें',
    'web.support.your_ticket_was_not_sent':
        'आपका टिकट नहीं भेजा जा सका। कृपया दोबारा कोशिश करें।',
    'web.tracking.active_diagnostic_and_service_underway':
        'सेवा और जांच का काम चल रहा है।',
    'web.tracking.assigned': '{name} असाइन हुए',
    'web.tracking.booking': 'बुकिंग {displayReference}',
    'web.tracking.booking_cancelled': 'बुकिंग रद्द हो गई',
    'web.tracking.booking_placed': 'बुकिंग हो गई',
    'web.tracking.chat_with_specialist': 'विशेषज्ञ से चैट करें',
    'web.tracking.completion_pin': 'पूरा होने का PIN',
    'web.tracking.confirm': 'कन्फर्म',
    'web.tracking.confirm_cash_payment': 'नकद भुगतान कन्फर्म करें',
    'web.tracking.confirm_cash_payment_of_paid':
        'क्या विशेषज्ञ को ₹{totalPrice} नकद दे दिए गए हैं?',
    'web.tracking.confirm_completion_rate':
        'काम पूरा कन्फर्म करें और रेटिंग दें',
    'web.tracking.confirm_entry_start_service':
        'एंट्री कन्फर्म करें और सेवा शुरू करें',
    'web.tracking.connecting_to_live_location':
        'लाइव लोकेशन से जुड़ रहे हैं...',
    'web.tracking.could_not_refresh_status_check':
        'स्थिति रिफ्रेश नहीं हो पाई। इंटरनेट जांचें।',
    'web.tracking.diagnostic_active_repair_underway':
        'जांच और रिपेयर का काम चल रहा है',
    'web.tracking.doorstep_arrival_repair': 'दरवाज़े पर पहुंचना और रिपेयर',
    'web.tracking.establishing_gps_connection_with_your':
        'आपके विशेषज्ञ से GPS कनेक्शन बन रहा है',
    'web.tracking.estimated_arrival_minutes': 'अनुमानित पहुंच: लगभग {eta} मिनट',
    'web.tracking.fixkaro_help_safety': 'FixKaro मदद और सुरक्षा',
    'web.tracking.id_verified': 'ID वेरिफाइड',
    'web.tracking.is_currently_offline': '{workerName} अभी ऑफलाइन हैं',
    'web.tracking.job_completed': 'काम पूरा हुआ',
    'web.tracking.live_gps_tracking': 'लाइव GPS ट्रैकिंग',
    'web.tracking.live_location_not_available': 'लाइव लोकेशन उपलब्ध नहीं है',
    'web.tracking.live_service_tracking': 'लाइव सेवा ट्रैकिंग',
    'web.tracking.live_updated_s_ago':
        'लाइव • {freshnessSecs} सेकंड पहले अपडेट हुआ',
    'web.tracking.location_will_resume_when_specialist':
        'विशेषज्ञ के ऑनलाइन आते ही लोकेशन दोबारा दिखेगी',
    'web.tracking.matching_specialist': 'विशेषज्ञ ढूंढा जा रहा है',
    'web.tracking.matching_your_specialist':
        'आपके लिए विशेषज्ञ ढूंढा जा रहा है...',
    'web.tracking.no_active_service_in_progress': 'कोई सेवा चालू नहीं है',
    'web.tracking.on_the_way': 'रास्ते में',
    'web.tracking.open_chat': 'चैट खोलें',
    'web.tracking.open_in_google_maps': 'Google Maps में खोलें',
    'web.tracking.order_confirmed_on_backend': 'ऑर्डर सर्वर पर कन्फर्म हो गया',
    'web.tracking.pay_online': '₹{totalPrice} ऑनलाइन भुगतान करें',
    'web.tracking.professional': 'प्रोफेशनल',
    'web.tracking.quality_check_invoice_generated':
        'क्वालिटी जांच और इनवॉइस तैयार',
    'web.tracking.refresh_status': 'स्टेटस रिफ्रेश करें',
    'web.tracking.repair_in_progress': 'रिपेयर चल रही है',
    'web.tracking.safety': 'सुरक्षा',
    'web.tracking.service_address': 'सेवा का पता: {fullAddress}',
    'web.tracking.service_completed': 'सेवा पूरी हुई',
    'web.tracking.service_execution': 'सेवा का काम',
    'web.tracking.service_marked_completed_thank_you':
        'सेवा पूरी मानी गई! धन्यवाद।',
    'web.tracking.service_started_specialist_is_now':
        'सेवा शुरू हो गई! विशेषज्ञ अब रिपेयर कर रहे हैं।',
    'web.tracking.service_verification_codes': 'सेवा वेरिफिकेशन कोड',
    'web.tracking.settle_with_cash': 'नकद में भुगतान करें',
    'web.tracking.share_after_work_is_done': 'काम पूरा होने के बाद बताएं',
    'web.tracking.share_with_pro_on_arrival': 'पहुंचने पर प्रो को बताएं',
    'web.tracking.specialist': 'विशेषज्ञ',
    'web.tracking.specialist_arrived_at_doorstep':
        'विशेषज्ञ दरवाज़े पर पहुंच गए',
    'web.tracking.specialist_arrived_at_location':
        'विशेषज्ञ लोकेशन पर पहुंच गए',
    'web.tracking.specialist_assigned': 'विशेषज्ञ असाइन हुए',
    'web.tracking.specialist_is_on_the_way': 'विशेषज्ञ रास्ते में हैं',
    'web.tracking.specialist_location_will_appear_here':
        'विशेषज्ञ की लोकेशन रास्ते में आने पर यहां दिखेगी',
    'web.tracking.start_service_otp': 'सेवा शुरू करने का OTP',
    'web.tracking.technician_is_en_route_to': 'तकनीशियन पते की ओर आ रहे हैं',
    'web.tracking.technician_is_waiting_at_your':
        'तकनीशियन आपके दरवाज़े/गेट पर इंतज़ार कर रहे हैं।',
    'web.tracking.view_booking_invoice_details':
        'बुकिंग और इनवॉइस का ब्योरा देखें',
    'web.tracking.view_receipt': 'रसीद देखें',
    'web.tracking.we_are_finding_your_professional':
        'हम आपके प्रोफेशनल को ढूंढ रहे हैं',
    'web.tracking.you_do_not_have_any':
        'अभी आपकी कोई बुकिंग रास्ते में या चालू नहीं है।',
    'web.tracking.your_professional_is_on_the': 'आपका प्रोफेशनल रास्ते में है।',
    'web.tracking.your_specialist_is_assigned': 'आपके विशेषज्ञ असाइन हो गए हैं',
    'web.booking_details.complaint_not_sent': 'आपकी शिकायत नहीं भेजी गई। इंटरनेट जांचें और फिर कोशिश करें।',
  },
};
