-- Keep codes already in the sequence. Assign the unused numbers to the
-- remaining rows in creation order, including soft-deleted rows.
BEGIN IMMEDIATE;

WITH
  slots AS MATERIALIZED (
    SELECT ROW_NUMBER() OVER (ORDER BY "id") AS number FROM "Customer"
  ),
  available AS MATERIALIZED (
    SELECT number, ROW_NUMBER() OVER (ORDER BY number) AS position
    FROM slots
    WHERE NOT EXISTS (
      SELECT 1 FROM "Customer" WHERE "code" = CAST(slots.number AS TEXT)
    )
  ),
  old_codes AS MATERIALIZED (
    SELECT "id", ROW_NUMBER() OVER (ORDER BY "id") AS position
    FROM "Customer"
    WHERE "code" <> CAST(CAST("code" AS INTEGER) AS TEXT)
       OR CAST("code" AS INTEGER) NOT BETWEEN 1 AND (SELECT COUNT(*) FROM "Customer")
  ),
  replacements AS MATERIALIZED (
    SELECT old_codes."id", CAST(available.number AS TEXT) AS code
    FROM old_codes JOIN available USING (position)
  )
UPDATE "Customer"
SET "code" = (SELECT code FROM replacements WHERE replacements."id" = "Customer"."id")
WHERE "id" IN (SELECT "id" FROM replacements);

INSERT INTO "Setting" ("key", "value", "updatedAt")
VALUES ('customer_code_last', (SELECT CAST(COUNT(*) AS TEXT) FROM "Customer"), CURRENT_TIMESTAMP)
ON CONFLICT ("key") DO UPDATE SET "value" = excluded."value", "updatedAt" = excluded."updatedAt";

WITH
  slots AS MATERIALIZED (
    SELECT ROW_NUMBER() OVER (ORDER BY "id") AS number FROM "Product"
  ),
  available AS MATERIALIZED (
    SELECT number, ROW_NUMBER() OVER (ORDER BY number) AS position
    FROM slots
    WHERE NOT EXISTS (
      SELECT 1 FROM "Product" WHERE "code" = CAST(slots.number AS TEXT)
    )
  ),
  old_codes AS MATERIALIZED (
    SELECT "id", ROW_NUMBER() OVER (ORDER BY "id") AS position
    FROM "Product"
    WHERE "code" <> CAST(CAST("code" AS INTEGER) AS TEXT)
       OR CAST("code" AS INTEGER) NOT BETWEEN 1 AND (SELECT COUNT(*) FROM "Product")
  ),
  replacements AS MATERIALIZED (
    SELECT old_codes."id", CAST(available.number AS TEXT) AS code
    FROM old_codes JOIN available USING (position)
  )
UPDATE "Product"
SET "code" = (SELECT code FROM replacements WHERE replacements."id" = "Product"."id")
WHERE "id" IN (SELECT "id" FROM replacements);

INSERT INTO "Setting" ("key", "value", "updatedAt")
VALUES ('product_code_last', (SELECT CAST(COUNT(*) AS TEXT) FROM "Product"), CURRENT_TIMESTAMP)
ON CONFLICT ("key") DO UPDATE SET "value" = excluded."value", "updatedAt" = excluded."updatedAt";

COMMIT;
