#!/bin/bash
# Path: /Users/bhupendrasharma/.gemini/antigravity/scratch/scout_analysis/launch_build.sh
set -e

WORKSPACE_DIR="/Users/bhupendrasharma/.gemini/antigravity/scratch/scout_analysis"
KEY_NAME="scout-build-key"
KEY_FILE="${WORKSPACE_DIR}/${KEY_NAME}.pem"
SG_NAME="scout-build-sg"
REGION=$(aws configure get region || echo "ap-south-1")

echo "=========================================="
echo "Motorola Edge 60 Fusion ROM AWS Build Tool"
echo "Region: ${REGION}"
echo "=========================================="

# 1. Check vCPU Quota to choose instance size
echo "Checking EC2 vCPU standard quota..."
QUOTA_VAL=$(aws service-quotas get-service-quota --service-code ec2 --quota-code L-1216C47A --query "Quota.Value" --output text)

if (( $(echo "$QUOTA_VAL >= 32.0" | bc -l) )); then
    INSTANCE_TYPE="c6i.8xlarge"
    JOBS=$(nproc 2>/dev/null || echo 32)
    echo "✔ 32 vCPU quota approved. Selected fast instance: ${INSTANCE_TYPE} (32 cores, 64GB RAM)"
else
    INSTANCE_TYPE="m6i.2xlarge"
    JOBS=8
    echo "⚠ Quota limit is ${QUOTA_VAL} vCPUs. Selected standard instance: ${INSTANCE_TYPE} (8 cores, 32GB RAM)"
fi

# 2. Get latest Ubuntu 22.04 LTS AMI ID
echo "Locating latest Ubuntu 22.04 LTS AMI..."
AMI_ID=$(aws ec2 describe-images --owners 099720109477 \
    --filters "Name=name,Values=ubuntu/images/hvm-ssd/ubuntu-jammy-22.04-amd64-server-*" \
    --query "sort_by(Images, &CreationDate)[-1].ImageId" --output text)
echo "✔ Found AMI: ${AMI_ID}"

# 3. Create SSH Key Pair
if [ ! -f "${KEY_FILE}" ]; then
    echo "Creating SSH Key Pair..."
    aws ec2 create-key-pair --key-name "${KEY_NAME}" --query "KeyMaterial" --output text > "${KEY_FILE}"
    chmod 400 "${KEY_FILE}"
    echo "✔ Saved key to: ${KEY_FILE}"
else
    echo "✔ Using existing SSH key: ${KEY_FILE}"
fi

# 4. Create Security Group and Authorize SSH from your current IP
SG_ID=$(aws ec2 describe-security-groups --filters "Name=group-name,Values=${SG_NAME}" --query "SecurityGroups[0].GroupId" --output text 2>/dev/null || echo "")

if [ -z "${SG_ID}" ] || [ "${SG_ID}" == "None" ]; then
    echo "Creating Security Group..."
    SG_ID=$(aws ec2 create-security-group --group-name "${SG_NAME}" --description "Security Group for Scout Android build" --query "GroupId" --output text)
    
    # Get current external IP
    MY_IP=$(curl -s https://checkip.amazonaws.com)
    aws ec2 authorize-security-group-ingress --group-id "${SG_ID}" --protocol tcp --port 22 --cidr "${MY_IP}/32"
    echo "✔ Created Security Group ${SG_ID} allowing SSH from ${MY_IP}"
else
    echo "✔ Using existing Security Group: ${SG_ID}"
fi

# 5. Launch EC2 Spot Instance
echo "Requesting Spot Instance (${INSTANCE_TYPE}) with 350GB GP3 storage..."
LAUNCH_SPEC='{
    "ImageId": "'"${AMI_ID}"'",
    "InstanceType": "'"${INSTANCE_TYPE}"'",
    "KeyName": "'"${KEY_NAME}"'",
    "SecurityGroupIds": ["'"${SG_ID}"'"],
    "BlockDeviceMappings": [
        {
            "DeviceName": "/dev/sda1",
            "Ebs": {
                "VolumeSize": 350,
                "VolumeType": "gp3",
                "DeleteOnTermination": true
            }
        }
    ]
}'

# Request Spot Instance
SPOT_REQ=$(aws ec2 run-instances \
    --cli-input-json "${LAUNCH_SPEC}" \
    --instance-initiated-shutdown-behavior terminate \
    --market-options '{"MarketType":"spot"}' \
    --query "Instances[0].InstanceId" --output text)

echo "✔ Spot Instance launch requested: ${SPOT_REQ}"

echo "Waiting for instance to receive public IP..."
PUBLIC_IP="None"
while [ "${PUBLIC_IP}" == "None" ] || [ -z "${PUBLIC_IP}" ]; do
    sleep 5
    PUBLIC_IP=$(aws ec2 describe-instances --instance-ids "${SPOT_REQ}" --query "Reservations[0].Instances[0].PublicIpAddress" --output text)
done
echo "✔ Instance IP: ${PUBLIC_IP}"

echo "Waiting for SSH to become available..."
until nc -z -w 3 "${PUBLIC_IP}" 22; do
    sleep 3
done
echo "✔ Remote SSH is active!"

# 6. Upload Custom Trees and Manifest files
echo "Uploading device tree, vendor tree, and manifests..."
ssh -o StrictHostKeyChecking=no -i "${KEY_FILE}" ubuntu@${PUBLIC_IP} "mkdir -p ~/scout_build/local_files"
scp -o StrictHostKeyChecking=no -i "${KEY_FILE}" -r "${WORKSPACE_DIR}/device_motorola_scout" ubuntu@${PUBLIC_IP}:~/scout_build/local_files/
scp -o StrictHostKeyChecking=no -i "${KEY_FILE}" -r "${WORKSPACE_DIR}/vendor_motorola_scout" ubuntu@${PUBLIC_IP}:~/scout_build/local_files/
scp -o StrictHostKeyChecking=no -i "${KEY_FILE}" "${WORKSPACE_DIR}/scout.xml" ubuntu@${PUBLIC_IP}:~/scout_build/local_files/
echo "✔ Uploaded configuration directories."

# 7. Create and write build script on the remote server
echo "Generating remote build script..."
ssh -o StrictHostKeyChecking=no -i "${KEY_FILE}" ubuntu@${PUBLIC_IP} "cat > ~/scout_build/build_script.sh" << 'EOF'
#!/bin/bash
set -e
exec > >(tee -a ~/scout_build/build.log) 2>&1

echo "==========================================="
echo "AWS BUILD SERVER INITIALIZED - STARTING BUILD"
echo "==========================================="

# Install build dependencies
sudo apt-get update
sudo apt-get install -y git-core gnupg flex bison build-essential zip curl zlib1g-dev \
    libc6-dev-i386 x11proto-core-dev libx11-dev lib32z1-dev libgl1-mesa-dev libxml2-utils \
    xsltproc unzip fontconfig python3 bc rs rsync libssl-dev libncurses5

# Setup Repo tool
mkdir -p ~/bin
curl https://storage.googleapis.com/git-repo-downloads/repo > ~/bin/repo
chmod a+x ~/bin/repo
export PATH=~/bin:$PATH
echo "export PATH=~/bin:\$PATH" >> ~/.bashrc

# Setup swap space (especially needed for 8-vCPU/32GB RAM builds)
echo "Setting up swap..."
sudo fallocate -l 16G /swapfile
sudo chmod 600 /swapfile
sudo mkswap /swapfile
sudo swapon /swapfile

# Configure Git
git config --global user.name "Scout Builder"
git config --global user.email "builder@scout.org"
git config --global color.ui false

# Initialize ROM source (LineageOS 23.0 - Android 16)
mkdir -p ~/android/lineage
cd ~/android/lineage
echo "Initializing ROM tree..."
repo init -u https://github.com/LineageOS/android.git -b lineage-23.2 --git-lfs --depth=1

# Sync repositories (using custom manifest)
mkdir -p .repo/local_manifests
cp ~/scout_build/local_files/scout.xml .repo/local_manifests/

echo "Syncing ROM sources..."
repo sync -c -j$(nproc) --force-sync --no-clone-bundle --no-tags

# Move Device and Vendor Trees to build paths
echo "Positioning device and vendor trees..."
mkdir -p device/motorola/scout
cp -r ~/scout_build/local_files/device_motorola_scout/* device/motorola/scout/

mkdir -p vendor/motorola/scout
cp -r ~/scout_build/local_files/vendor_motorola_scout/* vendor/motorola/scout/

# Sync kernel build manifests & build scout kernel modules
echo "Building kernel modules..."
cd ~/android/lineage
# To sync the custom kernel build modules
mkdir -p kernel/motorola
cd kernel/motorola
repo init -u https://github.com/FusionDroid/android_scout_kernel_manifest.git -b lineage-23.0
repo sync -c -j$(nproc)
# Correct defconfig in remote sync
sed -i 's/moto-mgk_64_k61-cybert.config/moto-mgk_64_k61-scout.config/g' build.sh
./build.sh

# Copy compiled kernel targets back to device tree
cd ~/android/lineage
mkdir -p device/motorola/scout/prebuilts
cp out/target/product/scout/obj/KLEAF_OBJ/dist/dtbo.img device/motorola/scout/prebuilts/
# Copy the compiled kernel modules to vendor_dlkm folder
mkdir -p device/motorola/scout/prebuilts/modules
cp out/target/product/scout/obj/KLEAF_OBJ/dist/*.ko device/motorola/scout/prebuilts/modules/

# Compile Lineage Recovery Image
echo "Compiling LineageOS Recovery..."
source build/envsetup.sh
lunch lineage_scout-userdebug
mka recoveryimage -j$(nproc)

echo "==========================================="
echo "BUILD SUCCESSFUL - UPLOADING OUTPUTS"
echo "==========================================="

# Upload outputs
cd out/target/product/scout/
curl -F "file=@recovery.img" https://file.io/ > ~/scout_build/upload_link.txt
echo "" >> ~/scout_build/upload_link.txt

# Post link to terminal or email, then auto-terminate
cat ~/scout_build/upload_link.txt

# Terminate instance (this command forces instance termination since initiated-shutdown-behavior is set to terminate)
sudo shutdown -h now
EOF

ssh -o StrictHostKeyChecking=no -i "${KEY_FILE}" ubuntu@${PUBLIC_IP} "chmod +x ~/scout_build/build_script.sh"

echo "=========================================="
echo "✔ Setup Completed Successfully!"
echo "Server is ready at: ssh -i ${KEY_FILE} ubuntu@${PUBLIC_IP}"
echo "------------------------------------------"
echo "To start the build, run:"
echo "ssh -i ${KEY_FILE} ubuntu@${PUBLIC_IP} 'nohup ~/scout_build/build_script.sh > ~/scout_build/output.log 2>&1 &'"
echo "=========================================="
