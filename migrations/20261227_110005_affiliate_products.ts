import { MigrateUpArgs, MigrateDownArgs, sql } from '@payloadcms/db-postgres'

export async function up({ db, payload, req }: MigrateUpArgs): Promise<void> {
  await db.execute(sql`
   CREATE TYPE "public"."enum_products_category" AS ENUM('art-books', 'artist-biographies', 'art-supplies', 'drawing-and-painting-materials', 'printmaking-supplies', 'art-history-references', 'prints-and-reproductions', 'other');
  CREATE TYPE "public"."enum_products_merchant" AS ENUM('amazon');
  CREATE TYPE "public"."enum_products_marketplace" AS ENUM('US', 'UK', 'DE', 'FR', 'CA', 'AU', 'ES');
  CREATE TYPE "public"."enum_products_approval" AS ENUM('draft', 'approved');
  CREATE TYPE "public"."enum__products_v_version_category" AS ENUM('art-books', 'artist-biographies', 'art-supplies', 'drawing-and-painting-materials', 'printmaking-supplies', 'art-history-references', 'prints-and-reproductions', 'other');
  CREATE TYPE "public"."enum__products_v_version_merchant" AS ENUM('amazon');
  CREATE TYPE "public"."enum__products_v_version_marketplace" AS ENUM('US', 'UK', 'DE', 'FR', 'CA', 'AU', 'ES');
  CREATE TYPE "public"."enum__products_v_version_approval" AS ENUM('draft', 'approved');
  CREATE TABLE "products" (
  	"id" serial PRIMARY KEY NOT NULL,
  	"internal_name" varchar NOT NULL,
  	"brand" varchar,
  	"image_id" integer,
  	"category" "enum_products_category" NOT NULL,
  	"merchant" "enum_products_merchant" DEFAULT 'amazon' NOT NULL,
  	"marketplace" "enum_products_marketplace" DEFAULT 'US' NOT NULL,
  	"asin" varchar NOT NULL,
  	"approval" "enum_products_approval" DEFAULT 'draft' NOT NULL,
  	"active" boolean DEFAULT false,
  	"last_verified" timestamp(3) with time zone,
  	"notes" varchar,
  	"updated_at" timestamp(3) with time zone DEFAULT now() NOT NULL,
  	"created_at" timestamp(3) with time zone DEFAULT now() NOT NULL
  );
  
  CREATE TABLE "products_locales" (
  	"title" varchar NOT NULL,
  	"description" varchar NOT NULL,
  	"id" serial PRIMARY KEY NOT NULL,
  	"_locale" "_locales" NOT NULL,
  	"_parent_id" integer NOT NULL
  );
  
  CREATE TABLE "_products_v" (
  	"id" serial PRIMARY KEY NOT NULL,
  	"parent_id" integer,
  	"version_internal_name" varchar NOT NULL,
  	"version_brand" varchar,
  	"version_image_id" integer,
  	"version_category" "enum__products_v_version_category" NOT NULL,
  	"version_merchant" "enum__products_v_version_merchant" DEFAULT 'amazon' NOT NULL,
  	"version_marketplace" "enum__products_v_version_marketplace" DEFAULT 'US' NOT NULL,
  	"version_asin" varchar NOT NULL,
  	"version_approval" "enum__products_v_version_approval" DEFAULT 'draft' NOT NULL,
  	"version_active" boolean DEFAULT false,
  	"version_last_verified" timestamp(3) with time zone,
  	"version_notes" varchar,
  	"version_updated_at" timestamp(3) with time zone,
  	"version_created_at" timestamp(3) with time zone,
  	"created_at" timestamp(3) with time zone DEFAULT now() NOT NULL,
  	"updated_at" timestamp(3) with time zone DEFAULT now() NOT NULL
  );
  
  CREATE TABLE "_products_v_locales" (
  	"version_title" varchar NOT NULL,
  	"version_description" varchar NOT NULL,
  	"id" serial PRIMARY KEY NOT NULL,
  	"_locale" "_locales" NOT NULL,
  	"_parent_id" integer NOT NULL
  );
  
  ALTER TABLE "payload_mcp_api_keys" ADD COLUMN "products_find" boolean DEFAULT false;
  ALTER TABLE "payload_mcp_api_keys" ADD COLUMN "payload_mcp_tool_draft_product" boolean DEFAULT false;
  ALTER TABLE "payload_mcp_api_keys" ADD COLUMN "payload_mcp_tool_set_product_recommendation" boolean DEFAULT false;
  ALTER TABLE "payload_mcp_api_keys" ADD COLUMN "payload_mcp_tool_find_product_articles" boolean DEFAULT false;
  ALTER TABLE "payload_locked_documents_rels" ADD COLUMN "products_id" integer;
  ALTER TABLE "products" ADD CONSTRAINT "products_image_id_media_id_fk" FOREIGN KEY ("image_id") REFERENCES "public"."media"("id") ON DELETE set null ON UPDATE no action;
  ALTER TABLE "products_locales" ADD CONSTRAINT "products_locales_parent_id_fk" FOREIGN KEY ("_parent_id") REFERENCES "public"."products"("id") ON DELETE cascade ON UPDATE no action;
  ALTER TABLE "_products_v" ADD CONSTRAINT "_products_v_parent_id_products_id_fk" FOREIGN KEY ("parent_id") REFERENCES "public"."products"("id") ON DELETE set null ON UPDATE no action;
  ALTER TABLE "_products_v" ADD CONSTRAINT "_products_v_version_image_id_media_id_fk" FOREIGN KEY ("version_image_id") REFERENCES "public"."media"("id") ON DELETE set null ON UPDATE no action;
  ALTER TABLE "_products_v_locales" ADD CONSTRAINT "_products_v_locales_parent_id_fk" FOREIGN KEY ("_parent_id") REFERENCES "public"."_products_v"("id") ON DELETE cascade ON UPDATE no action;
  CREATE UNIQUE INDEX "products_internal_name_idx" ON "products" USING btree ("internal_name");
  CREATE INDEX "products_image_idx" ON "products" USING btree ("image_id");
  CREATE INDEX "products_updated_at_idx" ON "products" USING btree ("updated_at");
  CREATE INDEX "products_created_at_idx" ON "products" USING btree ("created_at");
  CREATE UNIQUE INDEX "products_locales_locale_parent_id_unique" ON "products_locales" USING btree ("_locale","_parent_id");
  CREATE INDEX "_products_v_parent_idx" ON "_products_v" USING btree ("parent_id");
  CREATE INDEX "_products_v_version_version_internal_name_idx" ON "_products_v" USING btree ("version_internal_name");
  CREATE INDEX "_products_v_version_version_image_idx" ON "_products_v" USING btree ("version_image_id");
  CREATE INDEX "_products_v_version_version_updated_at_idx" ON "_products_v" USING btree ("version_updated_at");
  CREATE INDEX "_products_v_version_version_created_at_idx" ON "_products_v" USING btree ("version_created_at");
  CREATE INDEX "_products_v_created_at_idx" ON "_products_v" USING btree ("created_at");
  CREATE INDEX "_products_v_updated_at_idx" ON "_products_v" USING btree ("updated_at");
  CREATE UNIQUE INDEX "_products_v_locales_locale_parent_id_unique" ON "_products_v_locales" USING btree ("_locale","_parent_id");
  ALTER TABLE "payload_locked_documents_rels" ADD CONSTRAINT "payload_locked_documents_rels_products_fk" FOREIGN KEY ("products_id") REFERENCES "public"."products"("id") ON DELETE cascade ON UPDATE no action;
  CREATE INDEX "payload_locked_documents_rels_products_id_idx" ON "payload_locked_documents_rels" USING btree ("products_id");`)
}

export async function down({ db, payload, req }: MigrateDownArgs): Promise<void> {
  await db.execute(sql`
   ALTER TABLE "products" DISABLE ROW LEVEL SECURITY;
  ALTER TABLE "products_locales" DISABLE ROW LEVEL SECURITY;
  ALTER TABLE "_products_v" DISABLE ROW LEVEL SECURITY;
  ALTER TABLE "_products_v_locales" DISABLE ROW LEVEL SECURITY;
  DROP TABLE "products" CASCADE;
  DROP TABLE "products_locales" CASCADE;
  DROP TABLE "_products_v" CASCADE;
  DROP TABLE "_products_v_locales" CASCADE;
  ALTER TABLE "payload_locked_documents_rels" DROP CONSTRAINT "payload_locked_documents_rels_products_fk";
  
  DROP INDEX "payload_locked_documents_rels_products_id_idx";
  ALTER TABLE "payload_mcp_api_keys" DROP COLUMN "products_find";
  ALTER TABLE "payload_mcp_api_keys" DROP COLUMN "payload_mcp_tool_draft_product";
  ALTER TABLE "payload_mcp_api_keys" DROP COLUMN "payload_mcp_tool_set_product_recommendation";
  ALTER TABLE "payload_mcp_api_keys" DROP COLUMN "payload_mcp_tool_find_product_articles";
  ALTER TABLE "payload_locked_documents_rels" DROP COLUMN "products_id";
  DROP TYPE "public"."enum_products_category";
  DROP TYPE "public"."enum_products_merchant";
  DROP TYPE "public"."enum_products_marketplace";
  DROP TYPE "public"."enum_products_approval";
  DROP TYPE "public"."enum__products_v_version_category";
  DROP TYPE "public"."enum__products_v_version_merchant";
  DROP TYPE "public"."enum__products_v_version_marketplace";
  DROP TYPE "public"."enum__products_v_version_approval";`)
}
