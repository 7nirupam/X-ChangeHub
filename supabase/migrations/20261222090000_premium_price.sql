-- Only new purchases use the new price. Preserve receipts, expiry and pilot status.
update public.plans set amount_paise = 29900 where id = 'premium' and days = 30;
