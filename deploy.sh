OUTPUT=$(node -e "process.stdout.write(require('./apps/wiki/next.config.js').output ?? '')")

if [ "$OUTPUT" != "" ]; then
  echo "next.config.js 에서 \`output\` 속성 제거"
  exit 1
fi

export NS=deptno

TAG=latest
GIT_COMMIT=$(git rev-parse --short @)
CHANGE_CAUSE="$(date '+%Y%m%d-%H:%M:%S') $(git rev-parse --abbrev-ref @)@$(git show --no-patch --oneline)"
NAME=wiki
APP_MS=meilisearch-updater
YAML=../cluster-amd64/manifest/$NAME.yaml
PERMISSION="$(kubectl auth can-i update deployment -n deptno)"

set -e

echo $PERMISSION
if [[ "no" == $PERMISSION ]]; then
  echo "no permission"
  exit 1
fi
if [[ "error: You must be logged in to the server (Unauthorized)" == "$PERMISSION" ]]; then
  echo "not authorized"
  exit 1
fi

echo $YAML

docker build . \
 --progress plain \
 --platform linux/amd64 \
 --build-arg GIT_COMMIT=$GIT_COMMIT \
 -t harbor.deptno.dev/deptno/$NAME:$TAG \
 -t harbor.deptno.dev/deptno/$NAME:$GIT_COMMIT

docker push harbor.deptno.dev/deptno/$NAME:$TAG
docker push harbor.deptno.dev/deptno/$NAME:$GIT_COMMIT

# 커밋 태그로 바꾸는 본체와 초기화 컨테이너의 pull 정책도 함께 맞춘다.
sed -e "\|image: harbor.deptno.dev/deptno/$APP_MS:|,\|imagePullPolicy:| {
  s|$APP_MS:.*|$APP_MS:$GIT_COMMIT|
  s|imagePullPolicy: Always|imagePullPolicy: IfNotPresent|
}" -e "\|image: harbor.deptno.dev/deptno/$NAME:|,\|imagePullPolicy:| {
  s|$NAME:.*|$NAME:$GIT_COMMIT|
  s|imagePullPolicy: Always|imagePullPolicy: IfNotPresent|
}" "$YAML" | kubectl apply -f -

kubectl annotate -n $NS deployment/$NAME kubernetes.io/change-cause="$CHANGE_CAUSE"
