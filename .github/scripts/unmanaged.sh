#!/usr/bin/env bash
# AI Generated
# Lists objects in the cluster that a person or CI created (with kubectl or helm)
# but that no longer appear in the rendered tree. `kubectl apply` never deletes
# anything, so removing a file from the repo leaves its objects running.
#   unmanaged.sh <rendered.yaml>
# Skipped: objects with an ownerReference or written only by controllers (those
# are the controller's to clean up), and anything matching .github/unmanaged-ignore.
set -euo pipefail
export LC_ALL=C

rendered=$1
ignore="$(dirname "$0")/../unmanaged-ignore"

# Controller-only or high-churn kinds, left out to keep the listing fast.
skip='^(events(\.events\.k8s\.io)?|pods|replicasets\.apps|controllerrevisions\.apps|endpoints|endpointslices\.discovery\.k8s\.io|leases\.coordination\.k8s\.io|jobs\.batch|nodes|csinodes\.storage\.k8s\.io|ipaddresses\.networking\.k8s\.io|servicecidrs\.networking\.k8s\.io|cilium(identities|endpoints|endpointslices|nodes)\.cilium\.io|certificaterequests\.cert-manager\.io|(orders|challenges)\.acme\.cert-manager\.io)$'
types=$(kubectl api-resources --verbs=list,delete -o name | grep -Ev "$skip" | paste -sd, -)

managed=$(yq -N 'select(. != null) | .kind + "/" + (.metadata.namespace // "") + "/" + .metadata.name' "$rendered" | sort -u)

live=$(kubectl get "$types" -A -o json --show-managed-fields | jq -r '.items[]
  | select((.metadata.ownerReferences // []) == [])
  | select([.metadata.managedFields[]?.manager] | any(test("^(kubectl|helm)")))
  | "\(.kind)/\(.metadata.namespace // "")/\(.metadata.name)"' | sort -u)

patterns=$(grep -Ev '^[[:space:]]*(#|$)' "$ignore" || true)
comm -23 <(printf '%s\n' "$live") <(printf '%s\n' "$managed") | while read -r obj; do
  while read -r pat; do
    # shellcheck disable=SC2053 # $pat is a glob on purpose
    [[ -n "$pat" && "$obj" == $pat ]] && continue 2
  done <<<"$patterns"
  echo "$obj"
done
