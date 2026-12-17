#!/usr/bin/env bash
# Arras v3 en mainnet (decisiones 372 y 373 del dueno, 2026-12-17): la MISMA wasm revisada de v2 (ddc5121, sha256
# 1541525c...fa77) en una cuenta nueva, v3.<padre>, con otros parametros de `new` y del operador em, su capturer, su
# arbitro, su llave de tickets y su verificador ERC-8004 (payment-proof-v3.<padre>), y todas las llaves de los dos
# contratos borradas al final. v2 es inmutable y `new` es su techo para siempre (set_caps y update_operator solo bajan):
# por eso los topes nuevos van en un contrato nuevo, sin cambiar una linea del contrato. Corre scripts/mainnet-v2.sh
# (que lo reconoce por este nombre) con lo de v3; las guardas son las de v2 (docs/MAINNET.md, 8.4) mas las de v3 (10).
#
# Topes de v3 (unidades de 6 decimales del USDC nativo; arras-comun.sh, comun_topes v3):
#   new          tope_por_pago 1000000000 (1.000 USDC, decision 373), tope_tvl_global 10000000000 (10.000 USDC)
#   operador em  tope_tvl_operador 10000000000 (= global), tope_tvl_por_payer 10000000000 (sin tope por pagador: el
#                contrato no tiene un "sin tope" y este nunca corta antes que el del operador), ticket OBLIGATORIO (es
#                lo que reemplaza al tope por pagador: sin ticket el script no registra a em), fee_bps 1300, min_amount
#                10000, sponsor_max_por_payer 0,02 NEAR, arbitro con 7 dias, pool 0,1 NEAR: lo demas como v2.
#   En mainnet ninguno se cambia por variable (ARRAS_TOPE_*, ARRAS_FEE_BPS, ARRAS_MIN_AMOUNT, ...: abortan), ni las
#   cuentas y el operador: ARRAS_FEE_RECIPIENT, ARRAS_V3_CAPTURER, ARRAS_V3_ARBITRO, ARRAS_V3_PAYMENT_PROOF,
#   ARRAS_V3_VENTANA_ARBITRO y ARRAS_V3_TICKET abortan, y el padre es arras-escrow.near (docs/MAINNET.md, 10.1).
#
# EN SECO POR DEFECTO, como v2: sin bandera no ejecuta nada (ni una consulta de red); el modo real exige la bandera de
# LA MISMA red. Este script nunca imprime una llave ni el RPC de ARRAS_RPC.
#
# Uso: scripts/mainnet-v3.sh [--mainnet-ok | --testnet-ok] <paso>
#
#   wasm          builds reproducibles de ddc5121 (el escrow) y de 40eba87 (el verificador) y sus sha256 contra los pines
#   plan          cuentas, topes, wasm y el presupuesto en NEAR por paso y total; en real, contra el saldo del hub
#   1 fondeo      el hub manda al padre lo de v3 (codigo, estado y reserva libre), el capturer y el arbitro
#   2 cuentas     v3.<padre> (con todo lo del deploy), em-capturer-v3 y em-arbiter-v3, hijas del padre
#   3 usdc        storage_deposit de v3 en el USDC nativo (y de em-fees si le faltara)
#   4 deploy      sha256 y rev de la wasm contra los pines, deploy + `new` privado en una tx y codigo en cadena
#   5 operador    llave del ticket, register_operator em (capturer y arbitro de v3, ticket) y fund_operator_storage
#   6 capturer    FunctionCall key del capturer para v3 (release, refund, withdraw_for) y borrado de su FullAccess
#   7 arbitro     FunctionCall key del arbitro para v3 (resolve_dispute) y borrado de su FullAccess
#   8 sin-llaves  borra TODAS las llaves de v3 en una tx y exige view_access_key_list vacio
#   9 verificar   codigo, NEP-330 (rev), llaves, get_config, get_operator, capturer, arbitro, get_storage_health y,
#                 si ya existe, payment-proof-v3
#     todo        plan, fondeo, cuentas, usdc, deploy, operador, capturer, arbitro, sin-llaves, verificar, secretos, enlaces
#     humo        el humo con ticket: humo-cuentas (agent-v3, worker-v3), humo-presupuesto (2 x ARRAS_HUMO_MONTO, 0,10
#                 por defecto en v3, del hub para el agente), humo-pago (el agente autoriza 0,10, el capturer libera y
#                 retira), humo-disputa (0,10 que el arbitro devuelve entero al hub), humo-cierre, secretos y enlaces
#     payment-proof  despues del humo: payment-proof-v3.<padre> (1,4 NEAR del padre), deploy + new({"escrow": v3}),
#                 codigo, NEP-330 y get_config; su humo con los dos pagos del humo (el liberado da la otra parte, el de
#                 la disputa falla con ERC8004_ARV_E13) y recien entonces el borrado de su llave
#     medir       saldo y storage de cada cuenta y get_storage_health (solo lectura)
#     secretos    imprime (no corre) los comandos de AWS que suben cada llave nueva por NOMBRE y la borran del disco
#     enlaces     enlaces de NearBlocks de las cuentas y de cada tx anotada, y NEAR_ESCROW_CONTRACTS_<RED>
#
# Cuentas, roles y llaves: las de v2 con -v3 (em-capturer-v3, em-arbiter-v3, agent-v3, worker-v3; en SSM
# <prefijo>/em-capturer-v3, em-arbiter-v3, em-ticket-v3, humo-agente-v3 y humo-worker-v3). Las llaves de v3.<padre> y de
# payment-proof-v3.<padre> las crea el script en el llavero legacy y se borran en cadena (sin-llaves, payment-proof).
# Estado local: ~/.arras-despliegue/<red>/<padre>/v3.
#
# Variables: las de scripts/mainnet-v2.sh, con ARRAS_V3_<X> en vez de ARRAS_V2_<X> para las de cuentas y operador
# (ARRAS_V3_CAPTURER, ARRAS_V3_ARBITRO, ARRAS_V3_VENTANA_ARBITRO, ARRAS_V3_TICKET, ARRAS_V3_RESERVA, ARRAS_V3_POOL,
# ARRAS_V3_NEAR_CAPTURER, ARRAS_V3_ALLOWANCE_CAPTURER, ARRAS_V3_NEAR_ARBITRO, ARRAS_V3_ALLOWANCE_ARBITRO; un ARRAS_V2_ de
# esos aborta), las del humo como ARRAS_V3_HUMO_AGENTE y ARRAS_V3_HUMO_WORKER (ARRAS_HUMO_AGENTE y ARRAS_HUMO_WORKER
# abortan; ARRAS_HUMO_MONTO y los topes del humo son los mismos), las de la wasm del escrow con su nombre de v2
# (ARRAS_V2_REV, ARRAS_V2_WASM_SHA256, ARRAS_V2_WASM), y las
# del verificador: ARRAS_V3_PAYMENT_PROOF (payment-proof-v3.<padre>), ARRAS_V3_NEAR_PAYMENT_PROOF (1.4 NEAR),
# ARRAS_V3_PP_REV (40eba87e...8272), ARRAS_V3_PP_WASM_SHA256 (ea430d5f...e5a0), ARRAS_V3_PP_WASM.
set -euo pipefail
# shellcheck source=mainnet-v2.sh
. "$(cd "$(dirname "$0")" && pwd -P)/mainnet-v2.sh"
