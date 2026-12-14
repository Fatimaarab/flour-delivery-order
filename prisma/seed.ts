/**
 * داده نمونه برای دمو و آموزش پرسنل.
 *
 * ⚠️ محصولات، قیمت‌ها و مشتریان زیر **فرضی‌اند** و باید با اطلاعات واقعی
 * کارخانه جایگزین شوند. همه‌شان از طریق صفحات «محصولات» و «مشتریان» قابل
 * ویرایش‌اند — نیازی به تغییر کد نیست.
 */
import 'dotenv/config';
import { randomBytes } from 'node:crypto';
import { existsSync, readFileSync, writeFileSync } from 'node:fs';
import bcrypt from 'bcryptjs';
import { createWithCode } from '../server/lib/entityCode.js';
import { prisma } from '../server/lib/prisma.js';

const DEMO_PASSWORD = 'ard@1404';

/**
 * نام افراد، نه عنوان شغلی.
 *
 * پیش از این نام مدیر «مدیر سامانه» بود و بقیه عنوان نقش را داخل پرانتز
 * داشتند. همین رشته زیر امضای برگه حواله چاپ می‌شد؛ یعنی روی یک سند رسمی،
 * به‌جای نام امضاکننده، عنوان شغلی‌اش می‌نشست.
 *
 * این‌ها داده نمونه‌اند — نام واقعی هر کاربر از صفحه «کاربران» قابل ویرایش
 * است.
 */
const USERS = [
  { username: 'admin', fullName: 'علیرضا عرب‌آبادی', role: 'ADMIN' as const },
  { username: 'sales', fullName: 'علی رضایی', role: 'SALES' as const },
  { username: 'finance', fullName: 'مریم احمدی', role: 'FINANCE' as const },
  { username: 'warehouse', fullName: 'حسین کریمی', role: 'WAREHOUSE' as const },
  { username: 'viewer', fullName: 'سمیرا دادگر', role: 'VIEWER' as const },
];

// قیمت‌ها به ریال بر کیلوگرم — فرضی
const PRODUCTS = [
  {
    name: 'آرد خبازی نوع ۱ (یارانه‌ای)',
    description: 'سبوس‌گیری ۱۵٪ — مخصوص نان لواش و تافتون',
    bagWeightKg: 40,
    basePricePerKg: 12_000,
    pricingCategory: 'SUBSIDISED' as const,
    vatPercent: 0,
    initialStockKg: 240_000,
  },
  {
    name: 'آرد خبازی نوع ۲ (نیمه یارانه‌ای)',
    description: 'سبوس‌گیری ۱۸٪ — مخصوص نان بربری و سنگک',
    bagWeightKg: 40,
    basePricePerKg: 15_000,
    pricingCategory: 'SUBSIDISED' as const,
    vatPercent: 0,
    initialStockKg: 320_000,
  },
  {
    name: 'آرد ستاره فانتزی',
    description: 'سبوس‌گیری ۲۱٪ — مخصوص نان فانتزی و باگت',
    bagWeightKg: 40,
    basePricePerKg: 38_000,
    pricingCategory: 'FREE' as const,
    vatPercent: 10,
    initialStockKg: 160_000,
  },
  {
    name: 'آرد نول قنادی و صنعتی',
    description: 'سبوس‌گیری ۲۷٪ — مخصوص شیرینی‌پزی و کیک',
    bagWeightKg: 50,
    basePricePerKg: 46_000,
    pricingCategory: 'FREE' as const,
    vatPercent: 10,
    initialStockKg: 120_000,
  },
  {
    name: 'سبوس گندم',
    description: 'سبوس خالص — خوراک دام و طیور',
    bagWeightKg: 30,
    basePricePerKg: 9_000,
    pricingCategory: 'FREE' as const,
    vatPercent: 10,
    initialStockKg: 80_000,
  },
];

const CUSTOMERS = [
  {
    kind: 'INDIVIDUAL' as const,
    type: 'BAKERY' as const,
    name: 'نانوایی سنگک مرکزی برکت',
    nationalId: '0499370899',
    phone: '05143221100',
    address: 'نیشابور، خیابان امام رضا، پلاک ۱۲',
    creditLimit: 5_000_000_000,
    monthlyQuotaKg: 30_000,
  },
  {
    kind: 'COMPANY' as const,
    type: 'WHOLESALER' as const,
    name: 'شرکت تعاونی مصرف نانوایان مشهد',
    nationalId: '10380284655',
    economicCode: '411133335555',
    phone: '05138442200',
    address: 'مشهد، فاز دو شهرک صنعتی توس',
    creditLimit: 20_000_000_000,
    monthlyQuotaKg: 200_000,
  },
  {
    kind: 'COMPANY' as const,
    type: 'GUILD_INDUSTRY' as const,
    name: 'صنایع غذایی و شیرینی‌پزی طوس',
    nationalId: '10861234565',
    economicCode: '411199998888',
    phone: '05135410099',
    address: 'مشهد، شهرک صنعتی توس، فاز ۳',
    creditLimit: 12_000_000_000,
    monthlyQuotaKg: 0,
  },
  {
    kind: 'INDIVIDUAL' as const,
    type: 'BAKERY' as const,
    name: 'نان فانتزی و باگت بهاران',
    nationalId: '0790419904',
    phone: '05136098877',
    address: 'مشهد، بلوار وکیل‌آباد، نبش وکیل‌آباد ۲۲',
    creditLimit: 3_000_000_000,
    monthlyQuotaKg: 12_000,
  },
];

const SETTINGS = [
  { key: 'vat_percent_free', value: '10' },
  { key: 'vat_percent_subsidised', value: '0' },
  { key: 'receipt_validity_days', value: '7' },
  { key: 'weight_variance_percent', value: '2' },
  { key: 'company_name', value: 'شرکت آرد طلای سفید ماهان' },
  // پیشوند شماره حواله اینجا نیست: سال شمسی از تاریخ صدور گرفته می‌شود و
  // شمارنده هر سال خودکار از ۱ شروع می‌شود — نگاه کنید به serial.ts
];

/**
 * نصب روی سرور واقعی (`ARD_PRODUCTION=1`): بدون هیچ داده نمونه.
 *
 * فقط یک کاربر مدیر با رمز تصادفی (که نصب‌کننده می‌سازد و یک‌بار نشان می‌دهد)
 * و تنظیمات پایه ساخته می‌شود. مشتری، محصول، راننده و بقیه کاربران را خود
 * کارخانه با اطلاعات واقعی وارد می‌کند — قیمت‌های فرضی یا رمز `ard@1404`
 * نباید هرگز روی سیستم واقعی بماند.
 */
async function seedProduction() {
  const bootstrap = process.argv.includes('--bootstrap');
  if (!bootstrap || await prisma.user.count() === 0) {
    let password = process.env.ARD_ADMIN_PASSWORD;
    if (bootstrap) {
      const passwordFile = 'admin-password.txt';
      if (!existsSync(passwordFile)) {
        const generated = randomBytes(18).toString('base64url');
        writeFileSync(passwordFile, `Username: admin\r\nPassword: ${generated}\r\n`, { flag: 'wx', mode: 0o600 });
      }
      password = /^Password: ([A-Za-z0-9_-]+)\r?$/m.exec(readFileSync(passwordFile, 'utf8'))?.[1];
    }
    if (!password || password.length < 8) {
      throw new Error('The initial admin password is missing or too short (min 8).');
    }
    await prisma.user.upsert({
      where: { username: 'admin' },
      update: {},
      create: {
        username: 'admin',
        fullName: 'مدیر سیستم',
        role: 'ADMIN',
        passwordHash: await bcrypt.hash(password, 12),
      },
    });
  }
  for (const s of SETTINGS) {
    await prisma.setting.upsert({ where: { key: s.key }, update: {}, create: s });
  }
  console.log('Production settings initialized.');
}

async function main() {
  if (process.env.ARD_PRODUCTION === '1' || process.argv.includes('--bootstrap')) return seedProduction();

  const passwordHash = await bcrypt.hash(DEMO_PASSWORD, 12);

  for (const u of USERS) {
    await prisma.user.upsert({
      where: { username: u.username },
      update: { fullName: u.fullName, role: u.role },
      create: { ...u, passwordHash },
    });
  }
  console.log(`✔ ${USERS.length} کاربر نمونه ساخته شد`);

  for (const { initialStockKg, ...p } of PRODUCTS) {
    const existing = await prisma.product.findFirst({ where: { name: p.name, deletedAt: null } });
    const product = existing ?? await createWithCode('product', (tx, code) =>
      tx.product.create({
        data: { ...p, code, stock: { create: { onHandKg: initialStockKg } } },
      }),
    );
    await prisma.stock.upsert({
      where: { productId: product.id },
      update: {},
      create: { productId: product.id, onHandKg: initialStockKg, reservedKg: 0 },
    });
  }
  console.log(`✔ ${PRODUCTS.length} محصول و موجودی اولیه‌شان ثبت شد`);

  for (const c of CUSTOMERS) {
    const existing = await prisma.customer.findFirst({ where: { nationalId: c.nationalId, deletedAt: null } });
    if (!existing) {
      await createWithCode('customer', (tx, code) => tx.customer.create({ data: { ...c, code } }));
    }
  }
  console.log(`✔ ${CUSTOMERS.length} مشتری نمونه ساخته شد`);

  // رانندگان نمونه — فرضی؛ از بخش «رانندگان» قابل ویرایش و حذف‌اند
  const DRIVERS = [
    { fullName: 'اصغر محمدی', nationalId: '0499370899', mobile: '09123456789', plateNumber: '44ع789ایران77' },
    { fullName: 'حمید کاظمی', nationalId: '1234567891', mobile: '09151234567', plateNumber: '12ب345ایران10' },
  ];
  for (const d of DRIVERS) {
    await prisma.driver.upsert({ where: { nationalId: d.nationalId }, update: {}, create: d });
  }
  console.log(`✔ ${DRIVERS.length} راننده نمونه ساخته شد`);

  for (const s of SETTINGS) {
    await prisma.setting.upsert({
      where: { key: s.key },
      update: { value: s.value },
      create: s,
    });
  }
  console.log(`✔ ${SETTINGS.length} تنظیم پایه ثبت شد`);

  console.log(`\nرمز عبور همه کاربران نمونه: ${DEMO_PASSWORD}`);
  console.log('⚠️ پیش از استفاده واقعی، حتماً رمزها را عوض کنید.');
}

main()
  .catch((e) => {
    console.error(e);
    process.exit(1);
  })
  .finally(() => prisma.$disconnect());
