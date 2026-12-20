export type OrderStatus = 'pending' | 'awaiting_payment' | 'paid' | 'processing' | 'shipped' | 'delivered' | 'cancelled' | 'refunded';
export type PaymentStatus = 'pending' | 'awaiting_review' | 'paid' | 'rejected' | 'refunded';
export type PaymentMethod = 'cod' | 'bank_transfer';
export type ProductStatus = 'draft' | 'pending_review' | 'active' | 'archived';
export type SellerStatus = 'pending' | 'approved' | 'suspended' | 'rejected';

export interface Category {
  id: string; parent_id: string | null; slug: string; name_ar: string; name_en: string | null;
  description: string | null; image_url: string | null; icon: string | null;
  is_featured: boolean; is_active: boolean; sort_order: number;
}
export interface Brand {
  id: string; slug: string; name_ar: string; name_en: string | null; logo_url: string | null;
  is_active: boolean; sort_order: number;
}
export interface Banner {
  id: string; title: string; subtitle: string | null; image_url: string | null; link_url: string | null;
  placement: string; sort_order: number; is_active: boolean;
  starts_at: string | null; ends_at: string | null;
}
export interface Store {
  id: string; seller_id: string; slug: string; name: string; description: string | null;
  logo_url: string | null; banner_url: string | null; city: string | null; is_active: boolean;
  rating_avg: number; rating_count: number;
}
export interface ProductImage { id?: string; url: string; alt?: string | null; sort_order: number }
export interface ProductVariant {
  id: string; product_id: string; title: string; options: Record<string, unknown>;
  sku: string | null; barcode: string | null; price: number | null; is_active: boolean;
}
export interface InventoryRow { id?: string; product_id?: string; variant_id: string | null; quantity: number; low_stock_threshold?: number }
export interface Product {
  id: string; store_id: string; category_id: string | null; brand_id: string | null;
  slug: string; name_ar: string; name_en: string | null;
  short_description: string | null; description: string | null;
  price: number; compare_at_price: number | null; sku: string | null; barcode: string | null;
  unit: string | null; weight_kg: number | null;
  status: ProductStatus; is_featured: boolean; is_seasonal: boolean;
  rating_avg: number; rating_count: number; sales_count: number;
  created_at: string; updated_at: string;
  product_images?: ProductImage[];
  product_variants?: ProductVariant[];
  inventory?: InventoryRow[];
  seller_stores?: Pick<Store, 'id' | 'slug' | 'name' | 'city' | 'rating_avg' | 'rating_count'> | null;
  categories?: { id: string; slug: string; name_ar: string } | null;
  brands?: { id: string; slug: string; name_ar: string } | null;
}
export interface Review {
  id: string; product_id: string; user_id: string; rating: number;
  title: string | null; body: string | null; author_name: string | null;
  is_approved: boolean; created_at: string;
}
export interface ShippingMethod {
  id: string; name_ar: string; description: string | null; base_fee: number;
  free_threshold: number | null; estimated_days: string | null; is_active: boolean; sort_order: number;
}
export interface CartItem {
  id: string; cart_id: string; product_id: string; variant_id: string | null; quantity: number;
  products?: Product | null;
  product_variants?: ProductVariant | null;
}
export interface CartSummary {
  item_count: number; subtotal: number; discount: number; shipping: number; tax: number; total: number;
  coupon_code: string | null; coupon_id: string | null; coupon_error: string | null;
  shipping_method_id: string | null; shipping_method_name: string | null;
}
export interface Order {
  id: string; order_number: string; user_id: string; status: OrderStatus;
  payment_method: PaymentMethod; payment_status: PaymentStatus;
  shipping_method_id: string | null; shipping_method_name: string | null;
  subtotal: number; discount_total: number; shipping_total: number; tax_total: number; grand_total: number;
  currency: string; coupon_code: string | null;
  customer_name: string; customer_email: string | null; customer_phone: string; notes: string | null;
  created_at: string; updated_at: string;
}
export interface OrderItem {
  id: string; order_id: string; product_id: string | null; variant_id: string | null; store_id: string | null;
  product_name: string; variant_title: string | null; sku: string | null; image_url: string | null;
  unit_price: number; quantity: number; line_total: number;
  commission_rate: number; commission_amount: number; seller_net: number; payout_status: string;
  orders?: Order | null;
}
export interface OrderAddress {
  id: string; order_id: string; recipient_name: string; phone: string;
  state: string; city: string; area: string | null; street: string | null; notes: string | null;
}
export interface OrderStatusHistory { id: string; order_id: string; status: OrderStatus; note: string | null; created_at: string }
export interface Payment {
  id: string; order_id: string; method: PaymentMethod; status: PaymentStatus;
  amount: number; currency: string; proof_path: string | null; reference: string | null;
  review_note: string | null; paid_at: string | null; created_at: string;
}
export interface Address {
  id: string; user_id: string; label: string | null; recipient_name: string; phone: string;
  state: string; city: string; area: string | null; street: string | null; notes: string | null;
  is_default: boolean; created_at: string;
}
export interface Profile {
  id: string; user_id: string; full_name: string | null; email: string | null;
  phone: string | null; avatar_url: string | null;
}
export interface Seller {
  id: string; user_id: string | null; legal_name: string; phone: string | null; email: string | null;
  status: SellerStatus; commission_rate: number | null; created_at: string;
  seller_stores?: Store | Store[] | null;
}
export interface Coupon {
  id: string; code: string; description: string | null; type: 'percent' | 'fixed'; value: number;
  min_order_total: number; max_discount: number | null; usage_limit: number | null;
  per_user_limit: number | null; used_count: number;
  starts_at: string | null; ends_at: string | null; is_active: boolean;
}
export interface PageRow {
  id: string; slug: string; title: string; body: string | null; type: string;
  is_published: boolean; sort_order: number;
}
export interface StoreSetting { key: string; value: unknown; is_public: boolean }

export const ORDER_STATUS_AR: Record<OrderStatus, string> = {
  pending: 'قيد الانتظار', awaiting_payment: 'بانتظار الدفع', paid: 'مدفوع', processing: 'قيد التجهيز',
  shipped: 'تم الشحن', delivered: 'تم التسليم', cancelled: 'ملغي', refunded: 'مسترد',
};
export const PAYMENT_STATUS_AR: Record<PaymentStatus, string> = {
  pending: 'قيد الانتظار', awaiting_review: 'بانتظار المراجعة', paid: 'مدفوع', rejected: 'مرفوض', refunded: 'مسترد',
};
export const PRODUCT_STATUS_AR: Record<ProductStatus, string> = {
  draft: 'مسودة', pending_review: 'بانتظار الاعتماد', active: 'منشور', archived: 'مؤرشف',
};
export const SELLER_STATUS_AR: Record<SellerStatus, string> = {
  pending: 'قيد المراجعة', approved: 'معتمد', suspended: 'موقوف مؤقتاً', rejected: 'مرفوض',
};
export const CROP_SLUGS = ['karkade', 'tabaldi', 'aradeib', 'gudeim', 'gum-arabic', 'frankincense'];
export const SUDAN_STATES = [
  'الخرطوم', 'الجزيرة', 'نهر النيل', 'الشمالية', 'البحر الأحمر', 'كسلا', 'القضارف', 'النيل الأبيض',
  'النيل الأزرق', 'سنار', 'شمال كردفان', 'جنوب كردفان', 'غرب كردفان', 'شمال دارفور', 'جنوب دارفور',
  'شرق دارفور', 'غرب دارفور', 'وسط دارفور',
];
