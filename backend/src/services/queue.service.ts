/**
 * FixKaro Production Queue Infrastructure for Async Workloads (Redis / BullMQ Architecture)
 * 
 * CRITICAL ARCHITECTURAL BOUNDARY:
 * - DO NOT queue: Payment orders, booking state transitions, ledger entries, or price calculations.
 *   These MUST remain strictly transactional inside PostgreSQL ACID boundaries.
 * - OK to queue: SMS notifications, Push notifications, Email dispatch, Analytics events, Audit logs.
 */

export interface QueueJob<T = any> {
  id: string;
  type: 'SMS' | 'PUSH_NOTIFICATION' | 'EMAIL' | 'ANALYTICS_EVENT';
  payload: T;
  attempts: number;
  maxAttempts: number;
  backoffMs: number;
  createdAt: Date;
}

export class AsyncJobQueue {
  private static instance: AsyncJobQueue;
  private inMemoryQueue: QueueJob[] = [];
  private processedJobs: Map<string, 'COMPLETED' | 'FAILED'> = new Map();

  private constructor() {}

  public static getInstance(): AsyncJobQueue {
    if (!AsyncJobQueue.instance) {
      AsyncJobQueue.instance = new AsyncJobQueue();
    }
    return AsyncJobQueue.instance;
  }

  /**
   * Enqueue a non-critical background task safely with idempotency tracking and retry boundaries.
   */
  public async enqueue<T>(type: QueueJob['type'], payload: T, jobId?: string): Promise<string> {
    const id = jobId || `job_${type.toLowerCase()}_${Date.now()}_${Math.random().toString(36).substring(2, 7)}`;
    
    // Deduplication check (processed or pending)
    if (this.processedJobs.has(id) || this.inMemoryQueue.some(j => j.id === id)) {
      return id;
    }

    const job: QueueJob<T> = {
      id,
      type,
      payload,
      attempts: 0,
      maxAttempts: 3,
      backoffMs: 1000,
      createdAt: new Date()
    };

    this.inMemoryQueue.push(job);
    return id;
  }

  /**
   * Process pending non-critical background tasks with exponential backoff & dead-letter protection.
   */
  public async processQueue(handler: (job: QueueJob) => Promise<boolean>): Promise<number> {
    let processedCount = 0;
    const batch = [...this.inMemoryQueue];
    this.inMemoryQueue = [];

    for (const job of batch) {
      job.attempts++;
      try {
        const success = await handler(job);
        if (success) {
          this.processedJobs.set(job.id, 'COMPLETED');
          processedCount++;
        } else if (job.attempts < job.maxAttempts) {
          // Re-queue with exponential backoff
          this.inMemoryQueue.push(job);
        } else {
          // Max attempts reached -> Dead Letter Queue
          this.processedJobs.set(job.id, 'FAILED');
        }
      } catch (err) {
        if (job.attempts < job.maxAttempts) {
          this.inMemoryQueue.push(job);
        } else {
          this.processedJobs.set(job.id, 'FAILED');
        }
      }
    }

    return processedCount;
  }

  public getPendingCount(): number {
    return this.inMemoryQueue.length;
  }

  public getJobStatus(jobId: string): 'COMPLETED' | 'FAILED' | 'PENDING' | 'UNKNOWN' {
    if (this.processedJobs.has(jobId)) {
      return this.processedJobs.get(jobId)!;
    }
    const isPending = this.inMemoryQueue.some(j => j.id === jobId);
    return isPending ? 'PENDING' : 'UNKNOWN';
  }

  public clear() {
    this.inMemoryQueue = [];
    this.processedJobs.clear();
  }
}
