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
import re
import yaml, pathlib, sys
r=pathlib.Path('.')
L=lambda p: yaml.safe_load((r/p).read_text())
LALL=lambda p: [d for d in yaml.safe_load_all((r/p).read_text()) if d]
c=L('contracts/contract.yaml')
vw=[x for x in c['spec']['payloads'] if x.get('namespace')=='vaultwarden']
p=next(x for x in vw if x.get('responsibility')=='admin')
cp=next(x for x in vw if x.get('responsibility')=='config')
ap=[x for x in c['spec']['payloads'] if x.get('namespace')=='authelia' and x.get('responsibility')=='cookie'][0]
eso=LALL('apps/vaultwarden/base/security/external-secret.yaml')
edata=[x for d in eso for x in d.get('spec',{}).get('data',[])]
h=L('apps/vaultwarden/base/helm-release.yaml')['spec']['values']
t=L('apps/vaultwarden/base/networking/route-http.yaml')['spec']
n=L('apps/vaultwarden/base/networking/cnp.yaml')['spec']
g=[d for d in LALL('apps/authelia/base/networking/reference-grant.yaml')
   if d.get('metadata',{}).get('name')=='allow-externalauth-routes'][0]
v=h['controllers']['vaultwarden']['containers']['vaultwarden']
env={x['name']:x for x in v['env']}
f=[x for x in t['rules'][0].get('filters',[]) if x['type']=='ExternalAuth']
ok=[]
def ck(name,cond): ok.append(bool(cond)); print(('PASS ' if cond else 'FAIL ')+name)

def data_entry(key):
    found=[x for x in edata if x.get('secretKey')==key]
    return found[0] if len(found)==1 else {}

admin=data_entry('ADMIN_TOKEN')
sso=data_entry('SSO_CLIENT_SECRET')
admin_props={x['name']:x for x in p['properties']}
authelia_props={x['name']:x for x in ap['properties']}

ck('contract',p['path']=='k8s/vaultwarden/vaultwarden' and p['target']['secretName']=='vaultwarden-admin' and p['target']['keys']['admin_token']=='ADMIN_TOKEN' and p['properties'][0]['rotationOwner']=='converge')
ck('ESO<-contract',admin.get('secretKey')=='ADMIN_TOKEN' and admin.get('remoteRef',{}).get('key')==p['path'] and admin.get('remoteRef',{}).get('property')=='admin_token')
ck('OIDC ESO<-contract',sso.get('secretKey')=='SSO_CLIENT_SECRET' and sso.get('remoteRef',{}).get('key')==cp['path'] and sso.get('remoteRef',{}).get('property')=='sso_client_secret' and cp['target']['secretName']=='vaultwarden-config' and cp['target']['keys'].get('sso_client_secret')=='SSO_CLIENT_SECRET')
config_props={x['name']:x for x in cp['properties']}
ck('OIDC mirrored generators',config_props.get('sso_client_secret',{}).get('generator')=='external:VAULTWARDEN_OIDC_CLIENT_SECRET' and authelia_props.get('oidc_client_vaultwarden_secret',{}).get('generator')=='external:VAULTWARDEN_OIDC_CLIENT_SECRET')
ck('HR<-ESO',env['ADMIN_TOKEN']['valueFrom']['secretKeyRef']=={'name':'vaultwarden-admin','key':'ADMIN_TOKEN'} and env['SSO_CLIENT_SECRET']['valueFrom']['secretKeyRef']=={'name':'vaultwarden-config','key':'SSO_CLIENT_SECRET'})
ck('no inline secret values',not any(('value' in x and re.search('SECRET|TOKEN|PASSWORD',name)) for name,x in env.items()))
ck('port-chain',h['service']['vaultwarden']['ports']['http']=={'port':80,'targetPort':8080} and v['ports'][0]['containerPort']==8080 and n['ingress'][0]['toPorts'][0]['ports'][0]['port']=='8080')
ck('internal-only',[x['name'] for x in t['parentRefs']]==['internal-gateway'] and t['hostnames']==['vaultwarden.athanor.local'])
# Native OIDC owns the session: the old one-ExternalAuth-filter pin is now a
# zero-filter pin, and the ext-authz header allowlist must be gone with it.
ck('oidc-no-edge-filter',len(f)==0 and len(t['rules'][0].get('filters',[]))==0)
route_text=(r/'apps/vaultwarden/base/networking/route-http.yaml').read_text()
ck('oidc-no-legacy-ext-authz-headers','allowedHeaders' not in route_text and 'allowedResponseHeaders' not in route_text)
ck('route<-service',t['rules'][0]['backendRefs'][0]=={'name':h['global']['fullnameOverride'],'port':80})
# The ReferenceGrant existed only for the removed cross-ns ExternalAuth ref.
ck('grant-no-vaultwarden',not any(x.get('namespace')=='vaultwarden' for x in g['spec']['from']))
ck('grant-target-preserved',g['spec']['to'][0]['name']=='authelia-authelia')

authelia=L('apps/authelia/base/helm-release.yaml')['spec']['values']['configMap']['identity_providers']['oidc']
client=[x for x in authelia['clients'] if x.get('client_id')=='vaultwarden']
ck('oidc-client-unique',len(client)==1)
client=client[0]
ck('oidc-client-confidential',client.get('public') is False and client.get('token_endpoint_auth_method')=='client_secret_basic')
ck('oidc-client-redirect',client.get('redirect_uris')==['https://vaultwarden.athanor.local/identity/connect/oidc-signin'])
ck('oidc-client-scopes',sorted(client.get('scopes',[]))==['email','offline_access','openid','profile'])
ck('oidc-client-pkce',client.get('require_pkce') is True and client.get('pkce_challenge_method')=='S256')
ck('oidc-client-secret-path',client.get('client_secret',{}).get('path')=='/secrets/authelia-cookie/oidc_client_vaultwarden_secret')
aeso=[x for d in LALL('apps/authelia/base/security/external-secret.yaml') for x in d.get('spec',{}).get('data',[])]
asecret=[x for x in aeso if x.get('secretKey')=='oidc_client_vaultwarden_secret']
ck('oidc-authelia-eso',len(asecret)==1 and asecret[0].get('remoteRef',{}).get('key')=='k8s/authelia/authelia' and asecret[0].get('remoteRef',{}).get('property')=='oidc_client_vaultwarden_secret')

def val(name): return env.get(name,{}).get('value')
ck('oidc-sso-enabled',val('SSO_ENABLED')=='true' and val('SSO_ONLY')=='false')
ck('oidc-sso-authority',val('SSO_AUTHORITY')=='https://auth.athanor.local' and val('SSO_CLIENT_ID')=='vaultwarden')
ck('oidc-sso-pkce',val('SSO_PKCE')=='true')
requested=set(re.split(r'[,\s]+',val('SSO_SCOPES') or '')) - {''}
registered=set(client.get('scopes',[]))
ck('oidc-sso-scopes',{'email','profile'} <= requested <= registered)

ca='/etc/trust-manager/bundles/athanor-homelab-root-ca'
mounts=[m.get('path') for vol in h.get('persistence',{}).values() for m in (vol.get('globalMounts') or [])]
ck('oidc-hostalias',h['defaultPodOptions'].get('hostAliases')==[{'ip':'10.43.250.10','hostnames':['auth.athanor.local']}])
ck('oidc-noproxy',val('NO_PROXY')==val('no_proxy')=='auth.athanor.local,10.43.250.10,localhost,127.0.0.1')
ck('oidc-ca-mount',ca in mounts and val('SSL_CERT_FILE')==ca+'/ca.crt')
vns=L('apps/vaultwarden/base/namespace.yaml')
ck('oidc-root-ca-label',vns['metadata']['labels'].get('trust.athanor.io/root-ca') in (True,'true'))

issuer_egress=[e for e in n.get('egress',[]) if any(x.get('port')=='8443' for po in e.get('toPorts',[]) for x in po.get('ports',[]))]
ck('oidc-cnp-8443',len(issuer_egress)==1 and issuer_egress[0]['toEndpoints'][0]['matchLabels']=={'app.kubernetes.io/name':'authelia-in-cluster-issuer','k8s:io.kubernetes.pod.namespace':'authelia'})
issuer=L('apps/authelia/base/networking/in-cluster-issuer/cnp.yaml')['spec']
peer=lambda x:(x.get('matchLabels',{}).get('app.kubernetes.io/name'),x.get('matchLabels',{}).get('k8s:io.kubernetes.pod.namespace'))
consumers={peer(x) for ingress in issuer['ingress'] for x in ingress.get('fromEndpoints',[]) if any(p.get('port')=='8443' for po in ingress.get('toPorts',[]) for p in po.get('ports',[]))}
ck('oidc-issuer-consumer',('vaultwarden','vaultwarden') in consumers)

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
print('PASS' if all(ok) else 'FAIL')
sys.exit(0 if all(ok) else 1)
PY
