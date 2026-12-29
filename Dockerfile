# syntax=docker/dockerfile:1

# build the jar in its own stage so only the jar is copied into the final image; the jar is platform independent so
#   build it on the build platform
FROM --platform=$BUILDPLATFORM maven:3.10-eclipse-temurin-25 AS build

WORKDIR /build
COPY pom.xml .
COPY src src
COPY resources resources

# cache the maven repository between builds; skip the javadoc and sources jars (not needed in the image)
RUN --mount=type=cache,target=/root/.m2 \
  mvn -B package -Dmaven.javadoc.skip=true -Dmaven.source.skip=true &&\
  mkdir /smirest &&\
  cp target/smirest-*.jar /smirest/smirest.jar


FROM mbentley/debian:trixie
LABEL maintainer="Matt Bentley <mbentley@mbentley.net>"

# install the java runtime (debian rather than alpine since the nvidia-smi injected by the NVIDIA Container Toolkit
#   comes from the host driver and is built against glibc)
RUN apt-get update &&\
  DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends openjdk-25-jre-headless &&\
  rm -rf /var/lib/apt/lists/*

# have the NVIDIA Container Toolkit expose all GPUs and inject nvidia-smi (the 'utility' capability) into the container
ENV NVIDIA_VISIBLE_DEVICES=all \
  NVIDIA_DRIVER_CAPABILITIES=utility

# add non-root user (smirest)
RUN groupadd -g 514 smirest &&\
  useradd -u 514 -g 514 -d /home/smirest smirest

# standalone files; --link layers don't depend on the layers below them, so they stay cached (and the push can skip
#   them) when the layers above change

# jar, owned by smirest (numeric ids since --link can't look up names in the layers below)
COPY --link --chown=514:514 --from=build /smirest /opt/smirest

USER smirest
WORKDIR /opt/smirest
EXPOSE 8176
CMD ["java","-jar","/opt/smirest/smirest.jar"]
