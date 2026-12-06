#!/usr/bin/env bash
# Lanza UNA instancia GPU spot con el launch template humanoid-trainer, probando zonas hasta encontrar capacidad.
# La plantilla ya trae: spot one-time, terminar al apagar, apagado forzado a los 90 min, disco que se borra.
# Uso: scripts/launch-trainer.sh g6.2xlarge          -> instancia vacía (pruebas), imprime el instance-id
#      scripts/launch-trainer.sh g6.2xlarge --run    -> corrida diaria (scripts/remote/userdata-train.sh)
#      CODE_KEY=code/dev/x.tar.gz ... --run           -> corrida con un paquete de código distinto de main
#      RUN_MODE=preflight TRAIN_MIN=8 ... --run        -> prueba corta en GPU (curva + KL, sin medir ni grabar)
#      RECIPE=tasa_5x_menor ... --run                    -> fuerza una receta de configs/recipes.yaml
set -euo pipefail
TYPE="${1:?tipo de instancia, ej. g6.2xlarge}"
MODE="${2:-}"
P=(--profile humanoid --region us-east-1)
[[ "${GITHUB_ACTIONS:-}" == "true" ]] && P=(--region us-east-1)  # en Actions: credenciales OIDC
"$(dirname "$0")/check-aws-account.sh" >/dev/null
# Freno de costos (infra/guard/cost_guard.py): si está activo, no se lanza nada.
if b=$(aws ssm get-parameter "${P[@]}" --name /humanoid/guard/blocked --query Parameter.Value --output text 2>/dev/null); then
  echo "FRENO DE COSTOS ACTIVO: $b" >&2
  echo "El bloqueo diario se levanta solo mañana (UTC). Para levantarlo a mano: aws ssm delete-parameter --name /humanoid/guard/blocked --profile humanoid" >&2
  exit 2
fi
aws s3 cp s3://humanoid-artifacts-611606529792/guard/ledger.json - "${P[@]}" 2>/dev/null \
  | jq -r '.summary | "Gasto GPU hoy $\(.gpu_today_usd) | mes $\(.gpu_month_usd) | factura $\(.bill_month_usd)"' >&2 || true
running=$(aws ec2 describe-instances "${P[@]}" --filters Name=tag:Name,Values=humanoid-trainer \
  Name=instance-state-name,Values=pending,running --query 'length(Reservations[].Instances[])' --output text)
[[ "$running" == "0" ]] || { echo "Ya hay $running instancia(s) humanoid-trainer corriendo; no lanzo otra." >&2; exit 1; }
ERR=$(mktemp); UD=$(mktemp); trap 'rm -f "$ERR" "$UD"' EXIT
UD_ARGS=()
if [[ "$MODE" == "--run" ]]; then
  { head -1 "$(dirname "$0")/remote/userdata-train.sh"
    echo "export CODE_KEY=${CODE_KEY:-code/latest.tar.gz}"
    [[ -n "${RECIPE:-}" ]] && echo "export RECIPE=$RECIPE"
    [[ -n "${RUN_MODE:-}" ]] && echo "export RUN_MODE=$RUN_MODE TRAIN_MIN=${TRAIN_MIN:-35} FT_EVAL_EVERY=${FT_EVAL_EVERY:-5} WARMUP_EPOCHS=${WARMUP_EPOCHS:-10}"
    tail -n +2 "$(dirname "$0")/remote/userdata-train.sh"; } > "$UD"
  UD_ARGS=(--user-data "file://$UD")
fi
SG=$(aws ec2 describe-security-groups "${P[@]}" --filters Name=group-name,Values=humanoid-trainer --query 'SecurityGroups[0].GroupId' --output text)
# Zonas ordenadas por precio spot actual de este tipo.
mapfile -t AZS < <(aws ec2 describe-spot-price-history "${P[@]}" --instance-types "$TYPE" --product-descriptions Linux/UNIX \
  --start-time "$(date -u +%Y-%m-%dT%H:%M:%S)" --query 'SpotPriceHistory[].[SpotPrice,AvailabilityZone]' --output text | sort -n | awk '{print $2}')
for az in "${AZS[@]}"; do
  SUB=$(aws ec2 describe-subnets "${P[@]}" --filters "Name=tag:Name,Values=humanoid-public-$az" --query 'Subnets[0].SubnetId' --output text)
  [[ "$SUB" == "None" ]] && continue
  # shellcheck disable=SC2016  # $Latest es literal: la versión más reciente de la plantilla
  if id=$(aws ec2 run-instances "${P[@]}" --launch-template 'LaunchTemplateName=humanoid-trainer,Version=$Latest' \
      --instance-type "$TYPE" "${UD_ARGS[@]}" --network-interfaces "DeviceIndex=0,SubnetId=$SUB,Groups=$SG,AssociatePublicIpAddress=true,DeleteOnTermination=true" \
      --query 'Instances[0].InstanceId' --output text 2>"$ERR"); then
    echo "Lanzada $id ($TYPE) en $az" >&2; echo "$id"; exit 0
  fi
  echo "$az: $(grep -oE '\(([A-Za-z]+)\)' "$ERR" | head -1)" >&2
done
echo "Sin capacidad spot de $TYPE en ninguna zona con subred." >&2; exit 1
