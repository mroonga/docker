#!/bin/bash

set -eu

if [ $# != 2 ]; then
  echo "Usage: $0 CONTEXT IMAGE_NAME"
  echo " e.g.: $0 mysql-8.4 mysql84-mroonga"
  exit 1
fi

cd $(dirname $0)

context=$1
image_name=$2

timestamp=$(date +%s)
container_name="mroonga_build_test_${timestamp}"

eval $(grep -E -o '[a-z]+_version=[0-9.]+' $context/Dockerfile)
# The image tag may have a fourth update number such as "8.4.13.1", but
# the "version" variable has only three numbers such as "8.4.13".
mysql_version=$(head -n1 $context/Dockerfile | grep -E -o '[0-9.]{2,}' | cut -d. -f1-3)

function run_sql() {
  local sql="$1"
  docker container exec "${container_name}" mysql -uroot -sse "${sql}"
}

function assert() {
  local expected="$1"
  local actual="$2"
  if [ "${expected}" = "${actual}" ]; then
    return 0
  fi
  echo -e "Not match.\nexpected: <${expected}>\nactual  : <${actual}>"
  return 1
}

function cleanup() {
  sudo docker container stop "${container_name}"
  sudo docker container logs "${container_name}"
  sudo docker container rm "${container_name}"
}

trap cleanup EXIT
sudo docker container run \
  -d \
  -e MYSQL_ALLOW_EMPTY_PASSWORD=yes \
  --name $container_name \
  $image_name

### Should test.
while true ; do
  docker container exec "${container_name}" mysqladmin -uroot ping && break
  sleep 1
done

for i in {1..30}; do
  # Need to wait a bit until Mroonga is available.
  if [ -n "$(run_sql "SHOW VARIABLES LIKE 'mroonga_version'" 2> /dev/null)" ]; then
    break
  fi
  sleep 1
done

assert \
  "mroonga_libgroonga_version	${groonga_version}" \
  "$(run_sql "SHOW VARIABLES LIKE 'mroonga_libgroonga_version'")"
assert \
 "mroonga_version	${mroonga_version}" \
  "$(run_sql "SHOW VARIABLES LIKE 'mroonga_version'")"
assert \
  "version	${mysql_version}" \
  "$(run_sql "SHOW VARIABLES LIKE 'version'")"
