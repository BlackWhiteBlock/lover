/** 应用审核演示账号。固定验证码对列出的手机号生效，不发送真实短信。 */
export const REVIEW_PHONE = '18900000001';
export const REVIEW_PARTNER_PHONE = '18900000002';
/** 未绑定另一半的单身演示账号。 */
export const REVIEW_SOLO_PHONE = '18900000003';
export const REVIEW_CODE = '261203';

export function canonicalPhone(value: string) {
  return value.replace(/[\s-]/g, '').replace(/^\+?86/, '');
}

export function isReviewPhone(value: string) {
  return canonicalPhone(value) === REVIEW_PHONE;
}

/** 已绑定的审核号、其伴侣号，以及单身演示号，都可以用固定验证码登录。 */
export function isFixedCodePhone(value: string) {
  const phone = canonicalPhone(value);
  return phone === REVIEW_PHONE || phone === REVIEW_PARTNER_PHONE || phone === REVIEW_SOLO_PHONE;
}

export function isReviewCode(phone: string, code: string) {
  return isFixedCodePhone(phone) && code === REVIEW_CODE;
}

export function isReviewRequest(request: { body?: unknown }) {
  const phone = (request.body as { phone?: unknown } | undefined)?.phone;
  return typeof phone === 'string' && isReviewPhone(phone);
}
