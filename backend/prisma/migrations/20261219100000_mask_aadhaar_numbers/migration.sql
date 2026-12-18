-- Data only, no schema change. A full Aadhaar number is no longer kept: only its last four digits.
-- Applies to Aadhaar documents and to any other document whose number has exactly 12 digits, whatever
-- separates them (an Aadhaar typed under another type). Values already masked, or with four digits or fewer, are left alone, so
-- running this twice changes nothing. The full numbers are NOT recoverable afterwards (back-ups taken
-- before this migration still hold them until they expire).
UPDATE "worker_kyc_documents"
SET "document_number" = 'XXXXXXXX' || right(regexp_replace("document_number", '[^0-9]', '', 'g'), 4)
WHERE length(regexp_replace("document_number", '[^0-9]', '', 'g')) > 4
  AND (
    "document_type" = 'AADHAAR'
    OR length(regexp_replace("document_number", '[^0-9]', '', 'g')) = 12
  );
