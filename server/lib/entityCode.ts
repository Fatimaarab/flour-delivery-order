import type { Prisma } from '@prisma/client';
import { prisma } from './prisma.js';

export async function createWithCode<T>(
  entity: 'customer' | 'product',
  create: (tx: Prisma.TransactionClient, code: string) => Promise<T>,
): Promise<T> {
  const key = `${entity}_code_last`;
  return prisma.$transaction(async (tx) => {
    while (true) {
      // Take SQLite's write lock before checking for codes entered manually.
      const [counter] = await tx.$queryRaw<{ value: string }[]>`
        INSERT INTO "Setting" ("key", "value", "updatedAt")
        VALUES (${key}, '1', ${new Date()})
        ON CONFLICT ("key") DO UPDATE SET
          "value" = CAST(CAST("value" AS INTEGER) + 1 AS TEXT),
          "updatedAt" = excluded."updatedAt"
        RETURNING "value"
      `;
      const code = counter.value;
      const query = { where: { code }, select: { id: true } } as const;
      const existing = entity === 'customer'
        ? await tx.customer.findUnique(query)
        : await tx.product.findUnique(query);
      if (!existing) return create(tx, code);
    }
  });
}
