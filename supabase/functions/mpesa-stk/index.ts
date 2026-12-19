import postgres from "npm:postgres@3.4.5";
import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};
const respond = (body: unknown, status = 200) =>
  new Response(JSON.stringify(body), {
    status,
    headers: { ...cors, "Content-Type": "application/json" },
  });

function darajaTimestamp() {
  const parts = new Intl.DateTimeFormat("en-CA", {
    timeZone: "Africa/Nairobi",
    year: "numeric",
    month: "2-digit",
    day: "2-digit",
    hour: "2-digit",
    minute: "2-digit",
    second: "2-digit",
    hourCycle: "h23",
  }).formatToParts(new Date());
  const value = (type: string) => parts.find((part) => part.type === type)?.value ?? "";
  return `${value("year")}${value("month")}${value("day")}${value("hour")}${value("minute")}${value("second")}`;
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  if (req.method !== "POST") return respond({ error: "Method not allowed" }, 405);
  const dbUrl = Deno.env.get("SUPABASE_DB_URL");
  if (!dbUrl) return respond({ error: "Direct database runtime credential missing" }, 503);
  const sql = postgres(dbUrl, { ssl: "require", prepare: false, max: 1 });

  try {
    const authorization = req.headers.get("Authorization");
    if (!authorization) return respond({ error: "Authentication required" }, 401);
    const supabaseUrl = Deno.env.get("SUPABASE_URL");
    const anonKey = Deno.env.get("SUPABASE_ANON_KEY") || Deno.env.get("SUPABASE_PUBLISHABLE_KEYS");
    if (!supabaseUrl || !anonKey) {
      return respond({ error: "Supabase auth runtime credentials missing" }, 503);
    }

    const userClient = createClient(supabaseUrl, anonKey, {
      global: { headers: { Authorization: authorization } },
    });
    const { data: { user }, error: userError } = await userClient.auth.getUser();
    if (userError || !user) return respond({ error: "Unauthorised" }, 401);

    const body = await req.json();
    const orderId = typeof body.order_id === "string" ? body.order_id : "";
    if (!orderId) return respond({ error: "Order reference is required" }, 400);

    const orders = await sql`
      select id,status,payment_status,total_kes,customer_id
      from public.orders
      where id=${orderId} and customer_id=${user.id}
      limit 1
    `;
    if (orders.length === 0) return respond({ error: "Order not found" }, 404);
    const order = orders[0];
    if (order.status !== "placed" || !["pending", "failed"].includes(order.payment_status)) {
      return respond({ error: "This order is not eligible for a payment attempt" }, 409);
    }

    const digits = String(body.phone || "").replace(/\D/g, "");
    const phone = digits.startsWith("0") ? `254${digits.slice(1)}` : digits;
    if (!/^254[17]\d{8}$/.test(phone)) {
      return respond({ error: "Use a valid Kenyan mobile number" }, 400);
    }
    const amount = Number(order.total_kes);
    if (!Number.isSafeInteger(amount) || amount <= 0) {
      return respond({ error: "Order total is invalid" }, 409);
    }

    const key = Deno.env.get("DARAJA_CONSUMER_KEY");
    const secret = Deno.env.get("DARAJA_CONSUMER_SECRET");
    const shortcode = Deno.env.get("DARAJA_SHORTCODE");
    const passkey = Deno.env.get("DARAJA_PASSKEY");
    if (!key || !secret || !shortcode || !passkey) {
      return respond({
        error: "Daraja credentials missing",
        missingVariableNames: [
          ...(!key ? ["DARAJA_CONSUMER_KEY"] : []),
          ...(!secret ? ["DARAJA_CONSUMER_SECRET"] : []),
          ...(!shortcode ? ["DARAJA_SHORTCODE"] : []),
          ...(!passkey ? ["DARAJA_PASSKEY"] : []),
        ],
      }, 503);
    }

    const existing = await sql`
      select id from public.payments
      where order_id=${order.id} and status='initiated'
      limit 1
    `;
    if (existing.length > 0) {
      throw new Error("PAYMENT_IN_PROGRESS");
    }
    const inserted = await sql`
      insert into public.payments(order_id,phone,amount_kes,status)
      values(${order.id},${phone},${amount},'initiated')
      returning id
    `;
    const attemptId = inserted[0].id;
    await sql`
      update public.orders
      set payment_status='initiated',updated_at=now()
      where id=${order.id}
        and payment_status=${order.payment_status}
        and status='placed'
    `;
    const persisted = await sql`
      select id,status from public.payments
      where id=${attemptId}
      limit 1
    `;
    if (persisted.length !== 1) {
      return respond({ error: "Payment record could not be persisted" }, 503);
    }

    const callbackUrl = Deno.env.get("DARAJA_CALLBACK_URL")
      || `${supabaseUrl}/functions/v1/mpesa-callback`;
    const host = Deno.env.get("DARAJA_ENV") === "production"
      ? "https://api.safaricom.co.ke"
      : "https://sandbox.safaricom.co.ke";

    const tokenResponse = await fetch(`${host}/oauth/v1/generate?grant_type=client_credentials`, {
      headers: { Authorization: `Basic ${btoa(`${key}:${secret}`)}` },
    });
    const tokenData = await tokenResponse.json();
    if (!tokenResponse.ok || typeof tokenData.access_token !== "string") {
      await sql`update public.payments set status='failed' where id=${attemptId}`;
      await sql`update public.orders set payment_status='failed',updated_at=now() where id=${order.id} and payment_status='initiated'`;
      return respond({ error: "Payment provider authentication failed" }, 502);
    }

    const ts = darajaTimestamp();
    const stkResponse = await fetch(`${host}/mpesa/stkpush/v1/processrequest`, {
      method: "POST",
      headers: {
        Authorization: `Bearer ${tokenData.access_token}`,
        "Content-Type": "application/json",
      },
      body: JSON.stringify({
        BusinessShortCode: shortcode,
        Password: btoa(`${shortcode}${passkey}${ts}`),
        Timestamp: ts,
        TransactionType: "CustomerPayBillOnline",
        Amount: amount,
        PartyA: phone,
        PartyB: shortcode,
        PhoneNumber: phone,
        CallBackURL: callbackUrl,
        AccountReference: `SOKO-${String(order.id).slice(0, 10)}`,
        TransactionDesc: "SokoLink order",
      }),
    });
    const result = await stkResponse.json();
    if (!stkResponse.ok || String(result.ResponseCode) !== "0"
        || typeof result.CheckoutRequestID !== "string"
        || typeof result.MerchantRequestID !== "string") {
      await sql`update public.payments set status='failed' where id=${attemptId}`;
      await sql`update public.orders set payment_status='failed',updated_at=now() where id=${order.id} and payment_status='initiated'`;
      return respond({ error: "M-Pesa prompt could not be initiated" }, 502);
    }

    await sql`
      update public.payments
      set merchant_request_id=${result.MerchantRequestID},
          checkout_request_id=${result.CheckoutRequestID},
          provider_result=${result}::jsonb
      where id=${attemptId}
    `;
    return respond({
      message: "M-Pesa prompt sent. Enter your PIN on your phone.",
      checkout_request_id: result.CheckoutRequestID,
    });
  } catch (error) {
    if (error instanceof Error && error.message === "PAYMENT_IN_PROGRESS") {
      return respond({ error: "A payment attempt is already in progress" }, 409);
    }
    return respond({
      error: "Could not initiate M-Pesa payment",
      detail: error instanceof Error ? error.message : String(error),
    }, 500);
  } finally {
    await sql.end({ timeout: 5 });
  }
});
