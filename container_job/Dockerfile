FROM hashicorp/terraform:latest AS terraform

FROM mcr.microsoft.com/azure-cli:azurelinux3.0

COPY --from=terraform /bin/terraform /usr/local/bin/terraform

WORKDIR /app
COPY main.tf backend.tf .terraform.lock.hcl generate_names.py run.sh ./

RUN sed -i 's/\r$//' run.sh

ENTRYPOINT ["bash", "run.sh"]
