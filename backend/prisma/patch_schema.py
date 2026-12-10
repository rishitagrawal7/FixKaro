"""Patch schema.prisma with new fields for Money Hub persistence."""

with open('backend/prisma/schema.prisma', 'rb') as f:
    content = f.read().decode('utf-8')

changes = []

# 1. PaymentRefund: add requester_id, idempotency_key, refund_method
OLD1 = (
    '  approvedByName  String?  @map("approved_by_name") @db.VarChar(150)\r\n'
    '  createdAt       DateTime @default(now()) @map("created_at") @db.Timestamptz\r\n'
    '  updatedAt       DateTime @updatedAt @map("updated_at") @db.Timestamptz\r\n'
    '\r\n'
    '  payment Payment @relation(fields: [paymentId], references: [id], onDelete: Cascade)\r\n'
    '\r\n'
    '  @@index([paymentId])\r\n'
    '  @@index([bookingId])\r\n'
    '  @@index([customerId])\r\n'
    '  @@map("payment_refunds")\r\n'
    '}'
)
NEW1 = (
    '  approvedByName  String?  @map("approved_by_name") @db.VarChar(150)\r\n'
    '  requesterId     String?  @map("requester_id") @db.VarChar(100)\r\n'
    '  requesterName   String?  @map("requester_name") @db.VarChar(150)\r\n'
    '  idempotencyKey  String?  @unique @map("idempotency_key") @db.VarChar(200)\r\n'
    '  refundMethod    String?  @default("ORIGINAL") @map("refund_method") @db.VarChar(30)\r\n'
    '  createdAt       DateTime @default(now()) @map("created_at") @db.Timestamptz\r\n'
    '  updatedAt       DateTime @updatedAt @map("updated_at") @db.Timestamptz\r\n'
    '\r\n'
    '  payment Payment @relation(fields: [paymentId], references: [id], onDelete: Cascade)\r\n'
    '\r\n'
    '  @@index([paymentId])\r\n'
    '  @@index([bookingId])\r\n'
    '  @@index([customerId])\r\n'
    '  @@map("payment_refunds")\r\n'
    '}'
)
if OLD1 in content:
    content = content.replace(OLD1, NEW1, 1)
    changes.append('PaymentRefund patched')
else:
    changes.append('PaymentRefund NOT FOUND')

# 2. FinancialLedgerEntry: add idempotency_key, transaction_group_id
OLD2 = (
    '  narrative       String   @db.Text\r\n'
    '  createdAt       DateTime @default(now()) @map("created_at") @db.Timestamptz\r\n'
    '\r\n'
    '  @@index([entityId])\r\n'
    '  @@index([bookingId])\r\n'
    '  @@map("financial_ledger_entries")\r\n'
    '}'
)
NEW2 = (
    '  narrative          String   @db.Text\r\n'
    '  idempotencyKey     String?  @unique @map("idempotency_key") @db.VarChar(200)\r\n'
    '  transactionGroupId String?  @map("transaction_group_id") @db.VarChar(100)\r\n'
    '  createdAt          DateTime @default(now()) @map("created_at") @db.Timestamptz\r\n'
    '\r\n'
    '  @@index([entityId])\r\n'
    '  @@index([bookingId])\r\n'
    '  @@index([transactionGroupId])\r\n'
    '  @@map("financial_ledger_entries")\r\n'
    '}'
)
if OLD2 in content:
    content = content.replace(OLD2, NEW2, 1)
    changes.append('FinancialLedgerEntry patched')
else:
    changes.append('FinancialLedgerEntry NOT FOUND')

# 3. PayoutBatch: add requester_id, requester_name
OLD3 = (
    '  disbursedAt      DateTime?         @map("disbursed_at") @db.Timestamptz\r\n'
    '  createdAt        DateTime          @default(now()) @map("created_at") @db.Timestamptz\r\n'
    '  updatedAt        DateTime          @updatedAt @map("updated_at") @db.Timestamptz\r\n'
    '  items            PayoutBatchItem[]\r\n'
    '\r\n'
    '  @@index([status])\r\n'
    '  @@map("payout_batches")\r\n'
    '}'
)
NEW3 = (
    '  disbursedAt      DateTime?         @map("disbursed_at") @db.Timestamptz\r\n'
    '  requesterId      String?           @map("requester_id") @db.VarChar(100)\r\n'
    '  requesterName    String?           @map("requester_name") @db.VarChar(150)\r\n'
    '  createdAt        DateTime          @default(now()) @map("created_at") @db.Timestamptz\r\n'
    '  updatedAt        DateTime          @updatedAt @map("updated_at") @db.Timestamptz\r\n'
    '  items            PayoutBatchItem[]\r\n'
    '\r\n'
    '  @@index([status])\r\n'
    '  @@map("payout_batches")\r\n'
    '}'
)
if OLD3 in content:
    content = content.replace(OLD3, NEW3, 1)
    changes.append('PayoutBatch patched')
else:
    changes.append('PayoutBatch NOT FOUND')

# 4. PayoutBatchItem: add utr_number
OLD4 = (
    '  status      String      @default("PENDING") @db.VarChar(30) // PENDING, PAID, FAILED\r\n'
    '\r\n'
    '  batch       PayoutBatch @relation(fields: [batchId], references: [id], onDelete: Cascade)\r\n'
    '\r\n'
    '  @@index([batchId])\r\n'
    '  @@index([workerId])\r\n'
    '  @@map("payout_batch_items")\r\n'
    '}'
)
NEW4 = (
    '  status      String      @default("PENDING") @db.VarChar(30) // PENDING, PAID, FAILED\r\n'
    '  utrNumber   String?     @map("utr_number") @db.VarChar(100)\r\n'
    '\r\n'
    '  batch       PayoutBatch @relation(fields: [batchId], references: [id], onDelete: Cascade)\r\n'
    '\r\n'
    '  @@index([batchId])\r\n'
    '  @@index([workerId])\r\n'
    '  @@map("payout_batch_items")\r\n'
    '}'
)
if OLD4 in content:
    content = content.replace(OLD4, NEW4, 1)
    changes.append('PayoutBatchItem patched')
else:
    changes.append('PayoutBatchItem NOT FOUND')

# 5. Append new models after SavedReport
NEW_MODELS = '''

// ==========================================
// BATCH 11: MONEY HUB PERSISTENCE
// ==========================================

model MoneyIdempotencyKey {
  id             String   @id @default(uuid()) @db.Uuid
  idempotencyKey String   @unique @map("idempotency_key") @db.VarChar(200)
  entityType     String   @map("entity_type") @db.VarChar(50)
  entityId       String?  @map("entity_id") @db.VarChar(100)
  createdAt      DateTime @default(now()) @map("created_at") @db.Timestamptz

  @@map("money_idempotency_keys")
}

model WorkerAdjustment {
  id              String   @id @default(uuid()) @db.Uuid
  workerId        String   @map("worker_id") @db.VarChar(100)
  workerName      String   @map("worker_name") @db.VarChar(150)
  type            String   @db.VarChar(20)
  amountPaise     BigInt   @map("amount_paise")
  reasonCode      String   @map("reason_code") @db.VarChar(100)
  reason          String   @db.Text
  status          String   @default("APPROVED") @db.VarChar(30)
  approvedById    String?  @map("approved_by_id") @db.VarChar(100)
  approvedByName  String?  @map("approved_by_name") @db.VarChar(150)
  requesterId     String?  @map("requester_id") @db.VarChar(100)
  requesterName   String?  @map("requester_name") @db.VarChar(150)
  idempotencyKey  String?  @unique @map("idempotency_key") @db.VarChar(200)
  createdAt       DateTime @default(now()) @map("created_at") @db.Timestamptz

  @@index([workerId])
  @@index([type])
  @@map("worker_adjustments")
}

model InvoiceCreditNote {
  id               String   @id @default(uuid()) @db.Uuid
  creditNoteNumber String   @unique @map("credit_note_number") @db.VarChar(100)
  invoiceId        String   @map("invoice_id") @db.VarChar(100)
  amountPaise      BigInt   @map("amount_paise")
  reason           String   @db.Text
  issuedById       String?  @map("issued_by_id") @db.VarChar(100)
  issuedByName     String?  @map("issued_by_name") @db.VarChar(150)
  isImmutable      Boolean  @default(true) @map("is_immutable")
  caNote           String?  @map("ca_note") @db.Text
  createdAt        DateTime @default(now()) @map("created_at") @db.Timestamptz

  @@index([invoiceId])
  @@map("invoice_credit_notes")
}

model NumberSequence {
  id            String   @id @default(uuid()) @db.Uuid
  sequenceName  String   @map("sequence_name") @db.VarChar(100)
  currentValue  BigInt   @default(0) @map("current_value")
  prefix        String?  @db.VarChar(50)
  year          Int?
  updatedAt     DateTime @default(now()) @updatedAt @map("updated_at") @db.Timestamptz

  @@unique([sequenceName, year])
  @@map("number_sequences")
}

model MoneyHubSetting {
  id            String   @id @default(uuid()) @db.Uuid
  settingKey    String   @unique @map("setting_key") @db.VarChar(100)
  settingValue  String   @map("setting_value") @db.Text
  updatedById   String?  @map("updated_by_id") @db.VarChar(100)
  updatedByName String?  @map("updated_by_name") @db.VarChar(150)
  updatedAt     DateTime @default(now()) @updatedAt @map("updated_at") @db.Timestamptz

  @@map("money_hub_settings")
}

model GatewaySettlementUpload {
  id                 String   @id @default(uuid()) @db.Uuid
  filename           String   @db.VarChar(255)
  uploadDate         DateTime @default(now()) @map("upload_date") @db.Date
  totalAmountPaise   BigInt   @default(0) @map("total_amount_paise")
  matchedCount       Int      @default(0) @map("matched_count")
  unmatchedCount     Int      @default(0) @map("unmatched_count")
  status             String   @default("PROCESSING") @db.VarChar(30)
  uploadedById       String?  @map("uploaded_by_id") @db.VarChar(100)
  uploadedByName     String?  @map("uploaded_by_name") @db.VarChar(150)
  createdAt          DateTime @default(now()) @map("created_at") @db.Timestamptz

  @@index([status])
  @@map("gateway_settlement_uploads")
}

model ReconciliationManualMatch {
  id             String   @id @default(uuid()) @db.Uuid
  paymentId      String?  @map("payment_id") @db.VarChar(100)
  gatewayOrderId String?  @map("gateway_order_id") @db.VarChar(100)
  matchReason    String   @map("match_reason") @db.Text
  matchedById    String?  @map("matched_by_id") @db.VarChar(100)
  matchedByName  String?  @map("matched_by_name") @db.VarChar(150)
  createdAt      DateTime @default(now()) @map("created_at") @db.Timestamptz

  @@map("reconciliation_manual_matches")
}
'''

SAVED_REPORT_END = (
    '  @@index([type])\r\n'
    '  @@map("saved_reports")\r\n'
    '}\r'
)
if SAVED_REPORT_END in content:
    content = content.replace(SAVED_REPORT_END, SAVED_REPORT_END + '\n' + NEW_MODELS)
    changes.append('New models appended')
else:
    # Try without \r
    SAVED_REPORT_END2 = (
        '  @@index([type])\r\n'
        '  @@map("saved_reports")\r\n'
        '}'
    )
    if SAVED_REPORT_END2 in content:
        content = content.replace(SAVED_REPORT_END2, SAVED_REPORT_END2 + '\n' + NEW_MODELS, 1)
        changes.append('New models appended (v2)')
    else:
        changes.append('SavedReport end NOT FOUND for new models')

with open('backend/prisma/schema.prisma', 'wb') as f:
    f.write(content.encode('utf-8'))

for c in changes:
    print(c)
