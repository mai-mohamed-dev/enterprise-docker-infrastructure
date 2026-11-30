#!/usr/bin/env bash
# =============================================================================
# Helper Script: Clone and Build vprofile Application Artifact
# Clones https://github.com/hkhcoder/vprofile-project.git
# Builds the WAR using Maven (or Docker Maven) and copies it to tomcat/vprofile-v2.war
# =============================================================================
set -euo pipefail

PROJECT_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$PROJECT_ROOT"

BUILD_DIR="$PROJECT_ROOT/.build-vprofile"
TOMCAT_DIR="$PROJECT_ROOT/tomcat"
REPO_URL="https://github.com/hkhcoder/vprofile-project.git"

echo "============================================================================="
echo "   Cloning and Building vProfile Application (hkhcoder/vprofile-project)     "
echo "============================================================================="

# Clean any previous build workspace
rm -rf "$BUILD_DIR"
mkdir -p "$BUILD_DIR"

echo "==> Cloning repository from: $REPO_URL ..."
git clone "$REPO_URL" "$BUILD_DIR"

cd "$BUILD_DIR"
# Read passwords dynamically from secrets/ folder
APP_DB_PASS="$(cat "$PROJECT_ROOT/secrets/APP_DB_PASS.txt" | tr -d '\r\n')"
RABBITMQ_PASS="$(cat "$PROJECT_ROOT/secrets/rabbitmq_password.txt" | tr -d '\r\n')"

echo "==> Configuring application.properties from secrets..."
cat << EOF > src/main/resources/application.properties
# JDBC Configuration for Database (MariaDB alias db01)
jdbc.driverClassName=com.mysql.jdbc.Driver
jdbc.url=jdbc:mysql://db01:3306/accounts?useUnicode=true&characterEncoding=UTF-8&zeroDateTimeBehavior=convertToNull
jdbc.username=admin
jdbc.password=${APP_DB_PASS}

# Memcached Configuration For Active and StandBy Host (alias mc01)
memcached.active.host=mc01
memcached.active.port=11211
memcached.standBy.host=mc01
memcached.standBy.port=11211

# RabbitMQ Configuration (alias rmq01)
rabbitmq.address=rmq01
rabbitmq.port=5672
rabbitmq.username=test
rabbitmq.password=${RABBITMQ_PASS}
elasticsearch.host=localhost
elasticsearch.port=9300
elasticsearch.cluster=vprofile
elasticsearch.node=vprofilenode
spring.servlet.multipart.max-file-size=128KB
spring.servlet.multipart.max-request-size=128KB
logging.level.org.springframework.security=DEBUG
spring.security.user.name=admin_vp
spring.security.user.password=admin_vp
spring.security.user.roles=ADMIN
spring.mvc.view.prefix=/WEB-INF/views/
spring.mvc.view.suffix=.jsp
spring.jpa.show-sql=false
spring.jpa.properties.hibernate.format_sql=false
logging.level.org.hibernate.SQL=OFF
logging.level.org.hibernate.type=OFF
logging.level.com.visualpathit.account.service.SecurityServiceImpl=OFF
EOF
echo "==> Building application artifact with Maven (skipping unit tests)..."
# Try using local mvn first, otherwise run via Docker Maven container
if command -v mvn &>/dev/null; then
    echo "    Using host Maven binary..."
    mvn clean install -DskipTests
elif command -v docker &>/dev/null; then
    echo "    Host Maven not detected. Using official Docker Maven builder..."
    docker run --rm \
        -v "$BUILD_DIR":/app \
        -w /app \
        maven:3.9-eclipse-temurin-11 \
        mvn clean install -DskipTests
else
    echo "ERROR: Neither 'mvn' nor 'docker' was found on PATH."
    echo "       Please install Maven or Docker to build the artifact."
    exit 1
fi

# Locate the generated WAR file
WAR_FILE=$(find target -maxdepth 1 -name "*.war" | head -n 1)

if [[ -z "$WAR_FILE" || ! -f "$WAR_FILE" ]]; then
    echo "ERROR: Maven build completed, but no .war file was found in target/."
    exit 1
fi

echo "==> Found artifact: $WAR_FILE"
cp "$WAR_FILE" "$TOMCAT_DIR/vprofile-v2.war"

echo "==> Successfully installed artifact to: $TOMCAT_DIR/vprofile-v2.war"
ls -lh "$TOMCAT_DIR/vprofile-v2.war"

# Clean up build directory
cd "$PROJECT_ROOT"
rm -rf "$BUILD_DIR"

echo "============================================================================="
echo "==> Done! You can now run 'docker compose build' or './Application_Containerization.sh'"
echo "============================================================================="
