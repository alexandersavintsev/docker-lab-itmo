param(
    [string]$Context = 'k3d-lab4'
)

$ErrorActionPreference = 'Stop'
$manifestDirectory = Join-Path $PSScriptRoot 'k8s'

function Invoke-Lab4Kubectl {
    & kubectl --context $Context --namespace lab4 @args
    if ($LASTEXITCODE -ne 0) {
        throw "kubectl failed with exit code $LASTEXITCODE"
    }
}

function New-Lab4Secret {
    param([string]$Name, [hashtable]$Values)

    $existing = Invoke-Lab4Kubectl get secret $Name --ignore-not-found -o name
    if ($existing) {
        return
    }

    $secret = @{
        apiVersion = 'v1'
        kind = 'Secret'
        metadata = @{
            name = $Name
            namespace = 'lab4'
            labels = @{ 'app.kubernetes.io/part-of' = 'lab4' }
        }
        type = 'Opaque'
        stringData = $Values
    }
    $secret | ConvertTo-Json -Depth 6 | & kubectl --context $Context create -f -
    if ($LASTEXITCODE -ne 0) {
        throw "Could not create Secret $Name"
    }
}

Invoke-Lab4Kubectl apply -f (Join-Path $manifestDirectory 'namespace.yaml')
New-Lab4Secret 'postgres-auth' @{
    POSTGRES_USER = 'postgres'
    POSTGRES_PASSWORD = [guid]::NewGuid().ToString('N')
}
New-Lab4Secret 'jupyterhub-auth' @{ password = [guid]::NewGuid().ToString('N') }

Invoke-Lab4Kubectl apply -f (Join-Path $manifestDirectory 'configmap.yaml') `
    -f (Join-Path $manifestDirectory 'postgres.yaml') `
    -f (Join-Path $manifestDirectory 'jupyterhub.yaml')

Invoke-Lab4Kubectl rollout status deployment/postgres --timeout=180s
Invoke-Lab4Kubectl rollout status deployment/jupyterhub --timeout=180s
Invoke-Lab4Kubectl get 'deployment,pod,service,pvc' --show-labels
