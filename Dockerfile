FROM registry.access.redhat.com/ubi9/ubi-minimal@sha256:969c614c9128a36df6652a1b2a4e8cd20f3bb8ee0e95b4a2942389d374e82d74 AS base

RUN microdnf update -y && \
    microdnf install -y \
        git python-pip && \
    pip install --upgrade --no-cache-dir pip wheel && \
    microdnf clean all

FROM base as builder
WORKDIR /build

RUN pip install --no-cache tox
COPY README.md .
COPY pyproject.toml .
COPY tox.ini .
COPY caikit_nlp caikit_nlp
# .git is required for setuptools-scm get the version
COPY .git .git
RUN --mount=type=cache,target=/root/.cache/pip \
     tox -e build && \
     rm -rf .git


FROM base as deploy

RUN microdnf install -y gcc python3.11 python3.11-devel && \
    python3.11 -m venv --upgrade-deps /opt/caikit/

ENV VIRTUAL_ENV=/opt/caikit
ENV PATH="$VIRTUAL_ENV/bin:$PATH"

COPY --from=builder /build/dist/caikit_nlp*.whl /tmp/

RUN --mount=type=cache,target=/root/.cache/pip \
    python -m pip install --upgrade --no-cache-dir \
        "certifi>=2026.10.19" \
        "pip>=26.2.2" && \
    pip install /tmp/caikit_nlp*.whl && \
    rm /tmp/caikit_nlp*.whl && \
    microdnf remove -y gcc python3.11-devel && \
    pip install "fastapi>=0.115.4" && \
    microdnf clean all

COPY LICENSE /opt/caikit/
COPY README.md /opt/caikit/

RUN groupadd --system caikit --gid 1001 && \
    adduser --system --uid 1001 --gid 0 --groups caikit \
    --home-dir /caikit --shell /sbin/nologin \
    --comment "Caikit User" caikit

USER caikit

ENV RUNTIME_LIBRARY=caikit_nlp
# Optional: use `CONFIG_FILES` and the /caikit/ volume to explicitly provide a configuration file and models
# ENV CONFIG_FILES=/caikit/caikit.yml
VOLUME ["/caikit/"]
WORKDIR /caikit

# Quick functional check - the python resolver misses runtime constraints.
RUN python -c "import caikit_nlp"

CMD ["python"]
