#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/../.."
python_bin="$(command -v python3)"
if ! "$python_bin" -c 'import yaml' >/dev/null 2>&1 \
  && [[ -x /usr/bin/python3 ]] \
  && /usr/bin/python3 -c 'import yaml' >/dev/null 2>&1; then
  python_bin=/usr/bin/python3
fi
"$python_bin" - <<'PY'
import yaml, pathlib, sys
r=pathlib.Path('.')
L=lambda p: yaml.safe_load((r/p).read_text())
c=L('contracts/contract.yaml'); p=[x for x in c['spec']['payloads'] if x.get('namespace')=='vaultwarden']
assert len(p)==1; p=p[0]
e=L('apps/vaultwarden/base/security/external-secret.yaml')
h=L('apps/vaultwarden/base/helm-release.yaml')['spec']['values']
t=L('apps/vaultwarden/base/networking/route-http.yaml')['spec']
n=L('apps/vaultwarden/base/networking/cnp.yaml')['spec']
g=[d for d in yaml.safe_load_all((r/'apps/authelia/base/networking/reference-grant.yaml').read_text())
   if d and d.get('metadata',{}).get('name')=='allow-externalauth-routes'][0]
v=h['controllers']['vaultwarden']['containers']['vaultwarden']
env={x['name']:x for x in v['env']}
f=[x for x in t['rules'][0]['filters'] if x['type']=='ExternalAuth']
ok=[]
def ck(name,cond): ok.append(bool(cond)); print(('PASS ' if cond else 'FAIL ')+name)
ck('contract',p['path']=='k8s/vaultwarden/vaultwarden' and p['target']['secretName']=='vaultwarden-admin' and p['target']['keys']['admin_token']=='ADMIN_TOKEN' and p['properties'][0]['rotationOwner']=='converge')
ck('ESO<-contract',e['spec']['target']['name']==p['target']['secretName'] and e['spec']['data'][0]['secretKey']=='ADMIN_TOKEN' and e['spec']['data'][0]['remoteRef']['key']==p['path'] and e['spec']['data'][0]['remoteRef']['property']=='admin_token')
ck('HR<-ESO',env['ADMIN_TOKEN']['valueFrom']['secretKeyRef']=={'name':e['spec']['target']['name'],'key':'ADMIN_TOKEN'})
ck('port-chain',h['service']['vaultwarden']['ports']['http']=={'port':80,'targetPort':8080} and v['ports'][0]['containerPort']==8080 and n['ingress'][0]['toPorts'][0]['ports'][0]['port']=='8080')
ck('internal-only',[x['name'] for x in t['parentRefs']]==['internal-gateway'] and t['hostnames']==['vaultwarden.athanor.local'])
ck('edge-filter',len(f)==1 and len(t['rules'][0]['filters'])==1 and f[0]['externalAuth']['backendRef']=={'name':'authelia-authelia','namespace':'authelia','port':9091})
ck('route<-service',t['rules'][0]['backendRefs'][0]=={'name':h['global']['fullnameOverride'],'port':80})
ck('grant<-route',any(x.get('namespace')=='vaultwarden' for x in g['spec']['from']) and g['spec']['to'][0]['name']=='authelia-authelia')

k=L('apps/vaultwarden/production/kustomization.yaml')
domain_ops=[]
for p in k.get('patches') or []:
    patch=p.get('patch')
    if isinstance(patch,str):
        patch=yaml.safe_load(patch)
    if isinstance(patch,list):
        domain_ops.extend(
            x for x in patch
            if isinstance(x,dict)
            and str(x.get('path','')).endswith('/env/-')
            and isinstance(x.get('value'),dict)
            and x['value'].get('name')=='DOMAIN'
        )
expected_domain='https://'+t['hostnames'][0]
ck('domain-absent-in-base','DOMAIN' not in env)
ck('domain-overlay-parity',len(domain_ops)==1 and domain_ops[0]['value'].get('value')==expected_domain)

ip_ops=[]
for p in k.get('patches') or []:
    patch=p.get('patch')
    if isinstance(patch,str):
        patch=yaml.safe_load(patch)
    if isinstance(patch,list):
        ip_ops.extend(
            x['value'] for x in patch
            if isinstance(x,dict)
            and str(x.get('path','')).endswith('/env/-')
            and isinstance(x.get('value'),dict)
            and x['value'].get('name') in ('IP_HEADER','IP_HEADER_TRUSTED_PROXIES')
        )
ip_values={x.get('name'):x.get('value') for x in ip_ops}
ck('ip-header-base-default','IP_HEADER' not in env and 'IP_HEADER_TRUSTED_PROXIES' not in env)
ck('ip-header-forwarded',ip_values.get('IP_HEADER')=='X-Forwarded-For')
trusted=ip_values.get('IP_HEADER_TRUSTED_PROXIES','')
ck('ip-trusted-proxy-pinned',trusted.endswith('/32') and trusted not in ('all','local'))
sys.exit(0 if all(ok) else 1)
PY
