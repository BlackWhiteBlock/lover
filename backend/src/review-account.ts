/** 应用审核演示账号。固定验证码只对这一个手机号生效，不发送真实短信。 */
export const REVIEW_PHONE = '18900000001';
export const REVIEW_PARTNER_PHONE = '18900000002';
export const REVIEW_CODE = '261203';

export function canonicalPhone(value: string) {
  return value.replace(/[\s-]/g, '').replace(/^\+?86/, '');
}

export function isReviewPhone(value: string) {
  return canonicalPhone(value) === REVIEW_PHONE;
}

export function isReviewCode(phone: string, code: string) {
  return isReviewPhone(phone) && code === REVIEW_CODE;
}

export function isReviewRequest(request: { body?: unknown }) {
  const phone = (request.body as { phone?: unknown } | undefined)?.phone;
  return typeof phone === 'string' && isReviewPhone(phone);
}
