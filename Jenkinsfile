def sourceBranch = 'wip/vanilla-3tier'
def sourceCredentialsId = ''
def zotCredentialsId = 'zot-push'

def images = [
    [name: 'mysql',   context: '.', file: 'Containerfile.mysql'],
    [name: 'mlflow',  context: '.', file: 'Containerfile.mlflow'],
    [name: 'serving', context: '.', file: 'Containerfile.serving'],
    [name: 'fastapi', context: '.', file: 'Containerfile.fastapi'],
    [name: 'nginx',   context: '.', file: 'Containerfile.nginx']
]

pipeline {
    agent {
        label 'buildah'
    }

    options {
        skipDefaultCheckout()
        disableConcurrentBuilds()
        timeout(time: 120, unit: 'MINUTES')
    }

    parameters {
        choice(
            name: 'BUILD_NODE',
            choices: ['built-in', 'buildah'],
            description: 'Node for main builds. PRs and other branches use the buildah node.'
        )
    }

    environment {
        SOURCE_URL = 'https://kang-gitea.lab.terminal-lab.kr/lab/vanilla-3tier-arch'
        ZOT_HOST = 'kang-zot.lab.terminal-lab.kr'
        ZOT_PREFIX = 'aim'
        KUBE_NAMESPACE = 'dev'
        BUILDAH = '/home/jenkins/agent/buildah-overlay/buildah.sh'
        BUILDAH_ISOLATION = 'chroot'
    }

    stages {
        stage('Check build node') {
            steps {
                sh '''
                    set -eu
                    command -v git
                    if ! command -v buildah; then
                        echo 'Buildah is required on the selected Linux node.' >&2
                        exit 1
                    fi
                    "$BUILDAH" version
                    "$BUILDAH" info >/dev/null
                '''
            }
        }

        stage('Checkout and validate build inputs') {
            steps {
                script {
                    dir('source') {
                        deleteDir()
                        if (env.BRANCH_NAME || env.CHANGE_ID) {
                            checkout scm
                        } else {
                            def checkoutArgs = [url: env.SOURCE_URL, branch: sourceBranch]
                            if (sourceCredentialsId) {
                                checkoutArgs.credentialsId = sourceCredentialsId
                            }
                            git(checkoutArgs)
                        }

                        def revision = env.CHANGE_ID
                            ? "PR #${env.CHANGE_ID} (${env.CHANGE_BRANCH} -> ${env.CHANGE_TARGET})"
                            : (env.BRANCH_NAME ?: sourceBranch)

                        images.each { image ->
                            def path = "${image.context}/${image.file}"
                            if (!fileExists(path)) {
                                error "Missing ${path} in ${env.SOURCE_URL} (${revision})"
                            }
                        }

                        env.IMAGE_TAG = sh(returnStdout: true, script: '''
                            set -eu
                            commit=$(git rev-parse HEAD)
                            job_hash=$(printf '%s\\n%s\\n' "${JENKINS_URL:-}" "$JOB_NAME" | git hash-object --stdin)
                            printf '%s-%s-%s\\n' "$commit" "$job_hash" "$BUILD_NUMBER"
                        ''').trim()

                        echo "Source: ${env.SOURCE_URL} (${revision}), commit ${env.IMAGE_TAG.split('-')[0]}"
                    }
                }
            }
        }

        stage('Build OCI images') {
            steps {
                script {
                    dir('source') {
                        images.each { image ->
                            echo "Building ${image.name} from ${image.context}/${image.file}"
                            dir(image.context) {
                                withEnv(["IMAGE_NAME=${image.name}", "BUILD_FILE=${image.file}"]) {
                                    sh '''
                                        set -eu
                                        "$BUILDAH" build --format oci \\
                                            --layers \\
                                            --file "./$BUILD_FILE" \\
                                            --tag "localhost/ci-$ZOT_PREFIX/$IMAGE_NAME:$IMAGE_TAG" \\
                                            .
                                    '''
                                }
                            }
                        }
                    }
                }
            }
        }

        stage('Push images to Zot') {
            when {
                expression {
                    !env.CHANGE_ID &&
                    (!env.BRANCH_NAME || env.BRANCH_NAME == sourceBranch)
                }
            }
            steps {
                script {
                    dir('zot-output') {
                        deleteDir()
                        def publish = {
                            withEnv(["IMAGE_NAMES=${images.collect { it.name }.join(' ')}"]) {
                                sh '''
                                    set +x
                                    set -eu
                                    umask 077
                                    auth_dir=$(mktemp -d)
                                    trap 'rm -f -- "$auth_dir/auth.json" "$auth_dir/digest"; rmdir -- "$auth_dir"' EXIT
                                    auth_file="$auth_dir/auth.json"
                                    printf '{"auths":{}}\\n' > "$auth_file"

                                    if [ -n "${ZOT_USER:-}" ]; then
                                        printf '%s\\n' "$ZOT_PASSWORD" | "$BUILDAH" login \\
                                            --authfile "$auth_file" --tls-verify=true \\
                                            --username "$ZOT_USER" --password-stdin "$ZOT_HOST"
                                    fi
                                    unset ZOT_USER ZOT_PASSWORD

                                    : > images.txt
                                    for name in $IMAGE_NAMES; do
                                        repository="$ZOT_HOST/$ZOT_PREFIX/$name"
                                        tagged="$repository:$IMAGE_TAG"
                                        "$BUILDAH" push --tls-verify=true --authfile "$auth_file" \\
                                            --digestfile "$auth_dir/digest" \\
                                            "localhost/ci-$ZOT_PREFIX/$name:$IMAGE_TAG" \\
                                            "docker://$tagged"
                                        digest=$(cat "$auth_dir/digest")
                                        printf '%s  %s@%s\\n' "$tagged" "$repository" "$digest" >> images.txt
                                    done

                                    cat images.txt
                                '''
                            }
                        }

                        if (zotCredentialsId) {
                            withCredentials([usernamePassword(
                                credentialsId: zotCredentialsId,
                                usernameVariable: 'ZOT_USER',
                                passwordVariable: 'ZOT_PASSWORD'
                            )]) {
                                publish()
                            }
                        } else {
                            withEnv(['ZOT_USER=', 'ZOT_PASSWORD=']) {
                                publish()
                            }
                        }
                    }
                }
                archiveArtifacts artifacts: 'zot-output/images.txt'
            }
        }

        stage('Deploy to Kubernetes') {
            when {
                expression {
                    !env.CHANGE_ID && (!env.BRANCH_NAME || env.BRANCH_NAME == 'main') &&
                        fileExists('source/deploy-pod.yaml')
                }
            }
            steps {
                script {
                    def manifest = readFile(file: 'source/deploy-pod.yaml', encoding: 'UTF-8')
                    readFile('zot-output/images.txt').readLines().each { line ->
                        def digestRef = line.tokenize()[1]
                        def imageName = digestRef.substring(
                            digestRef.lastIndexOf('/') + 1, digestRef.indexOf('@')
                        )
                        manifest = manifest.replace("__IMAGE_${imageName.toUpperCase()}__".toString(), digestRef)
                    }

                    if (manifest.find(/__IMAGE_[A-Z0-9_]+__/)) {
                        error 'deploy-pod.yaml contains an image placeholder without a matching Zot image.'
                    }

                    def renderedPath = 'zot-output/deploy-pod.rendered.yaml'
                    try {
                        writeFile file: renderedPath, text: manifest, encoding: 'UTF-8'
                        withCredentials([file(credentialsId: 'kubeconfig-dev', variable: 'KUBECONFIG')]) {
                            sh '''
                                set -eu
                                command -v kubectl
                                kubectl --namespace "$KUBE_NAMESPACE" apply --dry-run=server -f zot-output/deploy-pod.rendered.yaml
                                kubectl --namespace "$KUBE_NAMESPACE" apply -f zot-output/deploy-pod.rendered.yaml
                            '''
                        }
                    } finally {
                        sh 'rm -f zot-output/deploy-pod.rendered.yaml'
                    }
                }
            }
        }
    }

    post {
        cleanup {
            script {
                if (env.IMAGE_TAG) {
                    withEnv(["IMAGE_NAMES=${images.collect { it.name }.join(' ')}"]) {
                        sh '''
                            for name in $IMAGE_NAMES; do
                                image="localhost/ci-$ZOT_PREFIX/$name:$IMAGE_TAG"
                                if "$BUILDAH" inspect --type image "$image" >/dev/null 2>&1; then
                                    "$BUILDAH" rmi "$image" || printf 'Could not remove %s\\n' "$image" >&2
                                fi
                            done
                        '''
                    }
                }
            }
        }
    }
}
