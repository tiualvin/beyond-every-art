import { MigrateUpArgs, MigrateDownArgs, sql } from '@payloadcms/db-postgres'

export async function up({ db, payload, req }: MigrateUpArgs): Promise<void> {
  await db.execute(sql`
   CREATE TYPE "public"."enum_app_notices_status" AS ENUM('draft', 'published');
  CREATE TYPE "public"."enum__app_notices_v_version_status" AS ENUM('draft', 'published');
  CREATE TYPE "public"."enum__app_notices_v_published_locale" AS ENUM('en', 'es', 'id', 'de', 'fr');
  CREATE TYPE "public"."enum_app_requests_topic" AS ENUM('Using the app', 'Missing artwork', 'Bug report', 'Feature request', 'Purchases', 'Privacy or deletion', 'Artwork rights');
  CREATE TABLE "app_notices_sections" (
  	"_order" integer NOT NULL,
  	"_parent_id" integer NOT NULL,
  	"id" varchar PRIMARY KEY NOT NULL,
  	"heading" varchar,
  	"body" varchar
  );
  
  CREATE TABLE "app_notices" (
  	"id" serial PRIMARY KEY NOT NULL,
  	"key" varchar,
  	"effective" timestamp(3) with time zone,
  	"approved" boolean DEFAULT false,
  	"updated_at" timestamp(3) with time zone DEFAULT now() NOT NULL,
  	"created_at" timestamp(3) with time zone DEFAULT now() NOT NULL,
  	"_status" "enum_app_notices_status" DEFAULT 'draft'
  );
  
  CREATE TABLE "_app_notices_v_version_sections" (
  	"_order" integer NOT NULL,
  	"_parent_id" integer NOT NULL,
  	"id" serial PRIMARY KEY NOT NULL,
  	"heading" varchar,
  	"body" varchar,
  	"_uuid" varchar
  );
  
  CREATE TABLE "_app_notices_v" (
  	"id" serial PRIMARY KEY NOT NULL,
  	"parent_id" integer,
  	"version_key" varchar,
  	"version_effective" timestamp(3) with time zone,
  	"version_approved" boolean DEFAULT false,
  	"version_updated_at" timestamp(3) with time zone,
  	"version_created_at" timestamp(3) with time zone,
  	"version__status" "enum__app_notices_v_version_status" DEFAULT 'draft',
  	"created_at" timestamp(3) with time zone DEFAULT now() NOT NULL,
  	"updated_at" timestamp(3) with time zone DEFAULT now() NOT NULL,
  	"snapshot" boolean,
  	"published_locale" "enum__app_notices_v_published_locale",
  	"latest" boolean
  );
  
  CREATE TABLE "app_requests" (
  	"id" serial PRIMARY KEY NOT NULL,
  	"app" varchar NOT NULL,
  	"topic" "enum_app_requests_topic" NOT NULL,
  	"email" varchar NOT NULL,
  	"message" varchar NOT NULL,
  	"resolved" boolean DEFAULT false,
  	"updated_at" timestamp(3) with time zone DEFAULT now() NOT NULL,
  	"created_at" timestamp(3) with time zone DEFAULT now() NOT NULL
  );
  
  ALTER TABLE "payload_locked_documents_rels" ADD COLUMN "app_notices_id" integer;
  ALTER TABLE "payload_locked_documents_rels" ADD COLUMN "app_requests_id" integer;
  ALTER TABLE "app_notices_sections" ADD CONSTRAINT "app_notices_sections_parent_id_fk" FOREIGN KEY ("_parent_id") REFERENCES "public"."app_notices"("id") ON DELETE cascade ON UPDATE no action;
  ALTER TABLE "_app_notices_v_version_sections" ADD CONSTRAINT "_app_notices_v_version_sections_parent_id_fk" FOREIGN KEY ("_parent_id") REFERENCES "public"."_app_notices_v"("id") ON DELETE cascade ON UPDATE no action;
  ALTER TABLE "_app_notices_v" ADD CONSTRAINT "_app_notices_v_parent_id_app_notices_id_fk" FOREIGN KEY ("parent_id") REFERENCES "public"."app_notices"("id") ON DELETE set null ON UPDATE no action;
  CREATE INDEX "app_notices_sections_order_idx" ON "app_notices_sections" USING btree ("_order");
  CREATE INDEX "app_notices_sections_parent_id_idx" ON "app_notices_sections" USING btree ("_parent_id");
  CREATE UNIQUE INDEX "app_notices_key_idx" ON "app_notices" USING btree ("key");
  CREATE INDEX "app_notices_updated_at_idx" ON "app_notices" USING btree ("updated_at");
  CREATE INDEX "app_notices_created_at_idx" ON "app_notices" USING btree ("created_at");
  CREATE INDEX "app_notices__status_idx" ON "app_notices" USING btree ("_status");
  CREATE INDEX "_app_notices_v_version_sections_order_idx" ON "_app_notices_v_version_sections" USING btree ("_order");
  CREATE INDEX "_app_notices_v_version_sections_parent_id_idx" ON "_app_notices_v_version_sections" USING btree ("_parent_id");
  CREATE INDEX "_app_notices_v_parent_idx" ON "_app_notices_v" USING btree ("parent_id");
  CREATE INDEX "_app_notices_v_version_version_key_idx" ON "_app_notices_v" USING btree ("version_key");
  CREATE INDEX "_app_notices_v_version_version_updated_at_idx" ON "_app_notices_v" USING btree ("version_updated_at");
  CREATE INDEX "_app_notices_v_version_version_created_at_idx" ON "_app_notices_v" USING btree ("version_created_at");
  CREATE INDEX "_app_notices_v_version_version__status_idx" ON "_app_notices_v" USING btree ("version__status");
  CREATE INDEX "_app_notices_v_created_at_idx" ON "_app_notices_v" USING btree ("created_at");
  CREATE INDEX "_app_notices_v_updated_at_idx" ON "_app_notices_v" USING btree ("updated_at");
  CREATE INDEX "_app_notices_v_snapshot_idx" ON "_app_notices_v" USING btree ("snapshot");
  CREATE INDEX "_app_notices_v_published_locale_idx" ON "_app_notices_v" USING btree ("published_locale");
  CREATE INDEX "_app_notices_v_latest_idx" ON "_app_notices_v" USING btree ("latest");
  CREATE INDEX "app_requests_updated_at_idx" ON "app_requests" USING btree ("updated_at");
  CREATE INDEX "app_requests_created_at_idx" ON "app_requests" USING btree ("created_at");
  ALTER TABLE "payload_locked_documents_rels" ADD CONSTRAINT "payload_locked_documents_rels_app_notices_fk" FOREIGN KEY ("app_notices_id") REFERENCES "public"."app_notices"("id") ON DELETE cascade ON UPDATE no action;
  ALTER TABLE "payload_locked_documents_rels" ADD CONSTRAINT "payload_locked_documents_rels_app_requests_fk" FOREIGN KEY ("app_requests_id") REFERENCES "public"."app_requests"("id") ON DELETE cascade ON UPDATE no action;
  CREATE INDEX "payload_locked_documents_rels_app_notices_id_idx" ON "payload_locked_documents_rels" USING btree ("app_notices_id");
  CREATE INDEX "payload_locked_documents_rels_app_requests_id_idx" ON "payload_locked_documents_rels" USING btree ("app_requests_id");`)
}

export async function down({ db, payload, req }: MigrateDownArgs): Promise<void> {
  await db.execute(sql`
   ALTER TABLE "app_notices_sections" DISABLE ROW LEVEL SECURITY;
  ALTER TABLE "app_notices" DISABLE ROW LEVEL SECURITY;
  ALTER TABLE "_app_notices_v_version_sections" DISABLE ROW LEVEL SECURITY;
  ALTER TABLE "_app_notices_v" DISABLE ROW LEVEL SECURITY;
  ALTER TABLE "app_requests" DISABLE ROW LEVEL SECURITY;
  DROP TABLE "app_notices_sections" CASCADE;
  DROP TABLE "app_notices" CASCADE;
  DROP TABLE "_app_notices_v_version_sections" CASCADE;
  DROP TABLE "_app_notices_v" CASCADE;
  DROP TABLE "app_requests" CASCADE;
  ALTER TABLE "payload_locked_documents_rels" DROP CONSTRAINT "payload_locked_documents_rels_app_notices_fk";
  
  ALTER TABLE "payload_locked_documents_rels" DROP CONSTRAINT "payload_locked_documents_rels_app_requests_fk";
  
  DROP INDEX "payload_locked_documents_rels_app_notices_id_idx";
  DROP INDEX "payload_locked_documents_rels_app_requests_id_idx";
  ALTER TABLE "payload_locked_documents_rels" DROP COLUMN "app_notices_id";
  ALTER TABLE "payload_locked_documents_rels" DROP COLUMN "app_requests_id";
  DROP TYPE "public"."enum_app_notices_status";
  DROP TYPE "public"."enum__app_notices_v_version_status";
  DROP TYPE "public"."enum__app_notices_v_published_locale";
  DROP TYPE "public"."enum_app_requests_topic";`)
}
