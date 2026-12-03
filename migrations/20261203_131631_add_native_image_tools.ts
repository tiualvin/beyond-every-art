import { MigrateUpArgs, MigrateDownArgs, sql } from '@payloadcms/db-postgres'

export async function up({ db, payload, req }: MigrateUpArgs): Promise<void> {
  await db.execute(sql`
   ALTER TABLE "media" ADD COLUMN "generated_upload_key" varchar;
  ALTER TABLE "payload_mcp_api_keys" ADD COLUMN "payload_mcp_tool_upload_generated_image" boolean DEFAULT false;
  ALTER TABLE "payload_mcp_api_keys" ADD COLUMN "payload_mcp_tool_get_missing_featured_images" boolean DEFAULT true;
  CREATE UNIQUE INDEX "media_generated_upload_key_idx" ON "media" USING btree ("generated_upload_key");`)

  // Backlog access follows the existing post-read capability. Live cover
  // writes require explicit consent and default off for all credentials.
  await db.execute(sql`
    UPDATE "payload_mcp_api_keys"
    SET "payload_mcp_tool_get_missing_featured_images" = COALESCE("posts_find", false);`)
}

export async function down({ db, payload, req }: MigrateDownArgs): Promise<void> {
  await db.execute(sql`
   DROP INDEX "media_generated_upload_key_idx";
  ALTER TABLE "media" DROP COLUMN "generated_upload_key";
  ALTER TABLE "payload_mcp_api_keys" DROP COLUMN "payload_mcp_tool_upload_generated_image";
  ALTER TABLE "payload_mcp_api_keys" DROP COLUMN "payload_mcp_tool_get_missing_featured_images";`)
}
