#!/bin/bash
# Test de bout en bout du serveur Royaumes (exécuté sur le runner, qui a internet).
U=https://xtbolgcxyegdwpvpcupc.supabase.co
K=sb_publishable_u2uC7CQjQ9YyMXF7Y89G8Q_Np6xKSk4
post() { curl -s -m 20 -X POST "$U$1" -H "apikey: $K" -H "Authorization: Bearer $T" -H "Content-Type: application/json" -d "$2"; }
T=$(curl -s -m 20 -X POST "$U/auth/v1/signup" -H "apikey: $K" -H "Content-Type: application/json" -d '{"data":{"jeu":"test"}}' | python3 -c "import sys,json;print(json.load(sys.stdin)['access_token'])")
echo "== join";  post /rest/v1/rpc/roy_join '{"p_nom":"Test automatique"}'; echo
echo "== daily"; post /rest/v1/rpc/roy_daily '{}' | head -c 200; echo
echo "== daily2 (doit refuser)"; post /rest/v1/rpc/roy_daily '{}' | head -c 200; echo
echo "== buy toit_bleu (250, doit refuser : 80 gemmes)"; post /rest/v1/rpc/roy_buy '{"p_offer":"toit_bleu"}' | head -c 200; echo
echo "== buy ban_bleu (120, doit refuser)"; post /rest/v1/rpc/roy_buy '{"p_offer":"ban_bleu"}' | head -c 200; echo
echo "== opponents"; post /rest/v1/rpc/roy_opponents '{}' > /tmp/opp.json; head -c 300 /tmp/opp.json; echo
D=$(python3 -c "import json;print(json.load(open('/tmp/opp.json'))[0]['user_id'])")
echo "== battle win"; post /rest/v1/rpc/roy_battle "{\"p_def\":\"$D\",\"p_win\":true}" | head -c 300; echo
echo "== battle trop tot (doit refuser)"; post /rest/v1/rpc/roy_battle "{\"p_def\":\"$D\",\"p_win\":true}" | head -c 200; echo
echo "== top"; post /rest/v1/rpc/roy_top '{}' | head -c 300; echo
echo "== pass niv1"; post /rest/v1/rpc/roy_claim_pass '{"p_level":1,"p_premium":false}' | head -c 200; echo
echo "== pay status"; post /functions/v1/royaumes-pay '{"action":"status"}'; echo
echo "== pay checkout"; post /functions/v1/royaumes-pay '{"action":"checkout","offer_id":"g1"}'; echo
echo "== tricherie : écrire ses gemmes (doit refuser)"; curl -s -m 20 -X PATCH "$U/rest/v1/royaumes_players?user_id=neq.0" -H "apikey: $K" -H "Authorization: Bearer $T" -H "Content-Type: application/json" -d '{"gems":99999}' | head -c 200; echo
# données de démonstration pour la revue visuelle hors ligne
post /rest/v1/rpc/roy_me '{}' > emu/mock_me.json
curl -s -m 20 "$U/rest/v1/royaumes_catalog?select=*&order=sort" -H "apikey: $K" -H "Authorization: Bearer $T" > emu/mock_cat.json
cp /tmp/opp.json emu/mock_opp.json
post /rest/v1/rpc/roy_top '{}' > emu/mock_top.json
post /rest/v1/rpc/roy_delete_me "{}" > /dev/null
