# Questions for the CA and the lawyer

Each block says what the app does **today** (branch `launch-blockers`), then what to ask. Figures:
`PILOT_CONFIRM_SHEET.md`. Ask for written answers.

## A. GST on the marketplace (CA)

**App today:** the customer pays listed price + **18% GST** on every service (+ ₹100 express), minus coupons.
GST is computed on the price before discount. FixKaro keeps **20%** commission of the job subtotal; the worker
gets 80% plus travel allowance. A ₹49 platform fee is recorded but not charged. Cash is collected by the
worker; online payments go to FixKaro. A ₹99 cancellation fee is kept from refunds.

1. Is FixKaro the **supplier** of the service (GST on the full price) or an **e-commerce operator** (GST on commission only)? Does section 9(5) CGST (housekeeping services such as plumbing and carpentering through an e-commerce operator) apply to our categories, including AC and appliance repair?
2. Is GST registration compulsory from the first rupee for us? Can we launch before we have a GSTIN, and must the app then charge **0%**?
3. Is 18% right for each category, and what SAC code goes with each?
4. When a worker is unregistered, who accounts for the GST on a **cash** job?
5. Is **TCS under section 52** due on amounts we collect for workers?
6. GST on the discounted price or the full price when we give the coupon? On the cancellation fee? On express fee and travel allowance?
7. If we charge the ₹49 platform fee, at what rate?

## B. Invoices and receipts (CA)

**App today:** shows a booking receipt; a tax-invoice record exists. No GSTIN, SAC code or sequential invoice
series has been checked. Sample invoice screens in admin show placeholder numbers.

8. What must the customer invoice contain (GSTIN, SAC, place of supply, CGST/SGST split, serial series), and in whose name is it issued?
9. What document do we give the worker for our commission (tax invoice monthly?), and credit notes for refunds?
10. Is e-invoicing needed at our size? How long must records be kept, and may we keep them without the customer's name after an account deletion?

## C. TDS and worker payouts (CA)

**App today:** pays workers by bank file from their earnings; **deducts no TDS**. A worker "tax documents"
screen that claimed TDS was deducted and showed invented figures is switched off in production.

11. Do we deduct TDS on worker payouts (section **194-O** for e-commerce participants, or 194C)? From what threshold, at what rate, and without PAN?
12. Which returns and certificates (26Q, 16A) do we file and give workers, and by when?
13. Do cash amounts the worker keeps count as payments by us for TDS?
14. How should cash-in-hand netted against payouts be booked?

## D. Payments and RBI position (CA + lawyer)

**App today:** online payments through Razorpay into our account; refunds back to source; workers collect cash
for us and hand it over; a manual fallback takes UPI to the company UPI ID. No money is held for customers as
a stored balance in the pilot (wallet modules are off).

15. Does collecting payment and paying workers later make us a **payment aggregator** needing RBI authorisation, or must we use **Razorpay Route / escrow** split settlement?
16. Is the manual company-UPI fallback acceptable?
17. Any limit or reporting duty on cash collected through workers (for example section 269ST)?

## E. Data protection, DPDP Act (lawyer)

**App today:** collects phone, name, addresses, location (worker tracking during a job), photos, chat, worker
ID documents (Aadhaar/PAN) and bank details (encrypted). Account deletion is immediate and removes personal
data, keeping booking and payment rows without identity; it is refused while money or a complaint is open.
Data is on our server and Firebase; SMS through MSG91; payments through Razorpay.

18. What must the notice and consent say, in which languages, and do we need separate consent for worker location and ID documents?
19. May we store Aadhaar numbers/images at all? What masking is required? (Numbers are currently stored as entered.)
20. Who must be our grievance officer / contact, and what response times apply?
21. Retention periods for KYC, chat, location and accounting records; is immediate erasure compatible with them?
22. Breach notification duties, and data processing agreements needed with Firebase, MSG91, Razorpay, hosting.
23. Rules for children's data and for keeping data outside India.

## F. Worker classification (lawyer)

**App today:** workers choose when to go online and which jobs to accept; prices are set by FixKaro;
cash limits, suspension and ratings are enforced by the platform.

24. Are workers independent contractors on these facts? What in the app or our conduct would make them employees?
25. Do the **Code on Social Security** platform/gig worker provisions apply (registration, contribution)? Any Madhya Pradesh rules?
26. Is police verification or insurance required or advisable for people entering homes?
27. Draft a worker agreement: commission, cash handling, liability for damage, termination, data.

## G. Terms, privacy and refunds (lawyer)

**App today:** in-app Terms and Privacy pages (English and Hindi) and `web/privacy-policy.html`: free cancellation
until the worker is on the way, then ₹99; 30-day re-work warranty; extra work only after in-app approval.

28. Review all three texts against what the app does (above) and the Consumer Protection (E-Commerce) Rules.
29. What refund and cancellation terms must be shown before payment?
30. Liability for damage or theft by a worker: what can we limit, and what insurance do we need?
31. May we call workers "verified" or "identity checked" on the basis of a manual document check?
32. What business registrations does Gwalior require (Shop Act, professional tax, trade licence)?
