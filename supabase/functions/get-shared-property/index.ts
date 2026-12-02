import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

const json = (body: unknown, status = 200) =>
  new Response(JSON.stringify(body), {
    status,
    headers: { ...cors, "Content-Type": "application/json; charset=utf-8", "Cache-Control": "no-store" },
  });

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  if (req.method !== "POST") return json({ error: "Method not allowed" }, 405);

  const url = Deno.env.get("SUPABASE_URL");
  const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
  if (!url || !serviceKey) return json({ error: "Sharing service is not configured." }, 500);

  let token = "";
  try {
    const body = await req.json();
    token = String(body?.token || "").trim();
  } catch {
    return json({ error: "Invalid request." }, 400);
  }
  if (!/^[a-f0-9]{32}$/i.test(token)) return json({ error: "This property link is invalid or unavailable." }, 404);

  const admin = createClient(url, serviceKey, { auth: { persistSession: false, autoRefreshToken: false } });
  const { data: share, error: shareError } = await admin
    .from("ds_v2_property_shares")
    .select("id,property_id,broker_id,expires_at,revoked_at")
    .eq("token", token)
    .maybeSingle();

  if (shareError || !share || share.revoked_at || new Date(share.expires_at).getTime() <= Date.now()) {
    return json({ error: "This property link has expired or is no longer available." }, 404);
  }

  const { data: property, error: propertyError } = await admin
    .from("ds_v2_properties")
    .select("id,title,location,property_type,listing_type,price,bedrooms,bathrooms,built_up_area,area_unit,description,features,media,inventory_category,availability,assigned_to")
    .eq("id", share.property_id)
    .maybeSingle();

  if (propertyError || !property || property.inventory_category === "public" ||
      !["available", "under_offer"].includes(property.availability)) {
    return json({ error: "This property is no longer available." }, 404);
  }

  const assignedByPrimary = property.assigned_to === share.broker_id;
  const { data: brokerAssignment, error: assignmentError } = await admin
    .from("ds_v2_property_brokers")
    .select("broker_id")
    .eq("property_id", property.id)
    .eq("broker_id", share.broker_id)
    .maybeSingle();

  if (assignmentError && !assignedByPrimary) return json({ error: "Unable to verify property access." }, 503);
  if (!assignedByPrimary && !brokerAssignment) return json({ error: "This property is no longer assigned to the sharing broker." }, 404);

  const { data: broker } = await admin
    .from("ds_v2_profiles")
    .select("full_name,phone")
    .eq("id", share.broker_id)
    .eq("active", true)
    .maybeSingle();

  if (!broker) return json({ error: "This property is no longer available." }, 404);

  const sourceMedia = Array.isArray(property.media) ? property.media : [];
  const media = [];
  for (const item of sourceMedia) {
    if (!item?.path) continue;
    const bucket = item.bucket || "ds-v2-property-media";
    if (!["ds-v2-property-media", "ds-v2-public-media"].includes(bucket)) continue;
    let mediaUrl = "";
    if (bucket === "ds-v2-public-media") {
      mediaUrl = admin.storage.from(bucket).getPublicUrl(item.path).data.publicUrl;
    } else {
      const { data: signed, error } = await admin.storage.from(bucket).createSignedUrl(item.path, 3600);
      if (error || !signed?.signedUrl) continue;
      mediaUrl = signed.signedUrl;
    }
    media.push({
      url: mediaUrl,
      type: String(item.mime_type || ""),
      name: String(item.name || "Property photo"),
      is_cover: Boolean(item.is_cover),
    });
  }

  return json({
    property: {
      title: property.title,
      location: property.location,
      property_type: property.property_type,
      listing_type: property.listing_type,
      price: property.price,
      bedrooms: property.bedrooms,
      bathrooms: property.bathrooms,
      built_up_area: property.built_up_area,
      area_unit: property.area_unit,
      description: property.description,
      features: Array.isArray(property.features) ? property.features.filter((x) => typeof x === "string") : [],
      availability: property.availability,
      media: media.sort((a, b) => Number(b.is_cover) - Number(a.is_cover)),
      broker: { name: broker.full_name || "Dream Space Broker", phone: broker.phone || null },
      expires_at: share.expires_at,
    },
  });
});
