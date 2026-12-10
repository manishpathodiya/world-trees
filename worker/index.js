export default {
  async fetch(request, env) {
    const corsHeaders = {
      'Access-Control-Allow-Origin': '*',
      'Access-Control-Allow-Methods': 'GET, POST, OPTIONS',
      'Access-Control-Allow-Headers': 'Content-Type',
    };

    if (request.method === 'OPTIONS') {
      return new Response(null, { headers: corsHeaders });
    }

    if (request.method === 'GET') {
      return Response.json(
        {
          status: 'ok',
          service: 'World Trees AI Scanner',
          hasKey: Boolean(env.GEMINI_API_KEY),
        },
        { headers: corsHeaders }
      );
    }

    if (request.method !== 'POST') {
      return Response.json(
        { error: 'Only POST requests are allowed.' },
        { status: 405, headers: corsHeaders }
      );
    }

    if (!env.GEMINI_API_KEY) {
      return Response.json(
        { error: 'Server missing GEMINI_API_KEY secret.' },
        { status: 500, headers: corsHeaders }
      );
    }

    try {
      const body = await request.json();
      const imageBase64 = body?.imageBase64;
      const mimeType = body?.mimeType || 'image/jpeg';
      const organ = body?.organ || 'auto';
      const language = body?.language || 'English';

      if (!imageBase64) {
        return Response.json(
          { error: 'Missing imageBase64 in request.' },
          { status: 400, headers: corsHeaders }
        );
      }

      const prompt = `You are an expert global botanist specializing in trees and plants worldwide (including Indian and tropical trees).
Identify the tree or plant shown in this image (focus: ${organ}).
Write commonName and shortInfo in ${language}. Keep scientificName, family, genus, and order in standard botanical Latin.
Return ONLY valid JSON matching this exact structure:
{
  "isPlant": true,
  "results": [
    {
      "commonName": "Common name in ${language}",
      "scientificName": "Genus species",
      "family": "Botanical family",
      "genus": "Genus",
      "order": "Botanical order",
      "confidence": 92,
      "shortInfo": "One concise sentence in ${language} about this tree or plant and its native region."
    }
  ]
}
Rules:
- Return up to 3 best matching species sorted by confidence (integer 0 to 100).
- Use verified accepted scientific names so they match Wikipedia and GBIF.
- If the image does not clearly show any plant, tree, leaf, flower, fruit, or bark, return {"isPlant": false, "results": []}.`;

      const models = ['gemini-3.5-flash-lite', 'gemini-3.8-flash', 'gemini-3.6-flash'];
      let lastError = '';

      for (const model of models) {
        const geminiUrl = `https://generativelanguage.googleapis.com/v1beta/models/${model}:generateContent`;
        const geminiRes = await fetch(geminiUrl, {
          method: 'POST',
          headers: {
            'Content-Type': 'application/json',
            'x-goog-api-key': env.GEMINI_API_KEY,
          },
          body: JSON.stringify({
            contents: [
              {
                parts: [
                  { text: prompt },
                  {
                    inline_data: {
                      mime_type: mimeType,
                      data: imageBase64,
                    },
                  },
                ],
              },
            ],
            generationConfig: {
              responseMimeType: 'application/json',
            },
          }),
        });

        if (geminiRes.ok) {
          const geminiData = await geminiRes.json();
          let rawText =
            geminiData?.candidates?.[0]?.content?.parts?.[0]?.text?.trim() || '{}';
          rawText = rawText.replace(/^```json\s*/i, '').replace(/```$/i, '').trim();
          const parsed = JSON.parse(rawText);
          parsed.modelUsed = model;
          return Response.json(parsed, { headers: corsHeaders });
        }

        lastError = `${model}: HTTP ${geminiRes.status} ${await geminiRes.text()}`;
      }

      return Response.json(
        { error: 'All Gemini models failed', details: lastError },
        { status: 502, headers: corsHeaders }
      );
    } catch (err) {
      return Response.json(
        { error: 'Failed to process image.', details: String(err) },
        { status: 500, headers: corsHeaders }
      );
    }
  },
};
