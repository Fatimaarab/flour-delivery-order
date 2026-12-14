export const CUSTOMER_TYPES = ['BAKERY', 'RURAL_COOPERATIVE', 'NOMADIC_COOPERATIVE', 'MILITARY'] as const;

export type CustomerType = (typeof CUSTOMER_TYPES)[number];

export const CUSTOMER_TYPE_LABELS: Record<CustomerType, string> = {
  BAKERY: 'نانوایان',
  RURAL_COOPERATIVE: 'تعاونی روستایی',
  NOMADIC_COOPERATIVE: 'تعاونی عشایری',
  MILITARY: 'نظامی',
};
