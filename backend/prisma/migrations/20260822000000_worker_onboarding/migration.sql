-- AlterTable
ALTER TABLE "worker_profiles" ADD COLUMN "avatar_url" VARCHAR(500),
ADD COLUMN "date_of_birth" DATE,
ADD COLUMN "gender" VARCHAR(20),
ADD COLUMN "address" TEXT,
ADD COLUMN "city" VARCHAR(100),
ADD COLUMN "pincode" VARCHAR(10),
ADD COLUMN "selected_services" TEXT[] DEFAULT ARRAY[]::TEXT[];
