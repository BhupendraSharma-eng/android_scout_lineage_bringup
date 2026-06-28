#!/usr/bin/env python3
# create_patches.py — Stage, commit, and format patches for the 4 modified repositories.
import os
import subprocess

repos = {
    "kernel_device_modules-6.1": "android_kernel_motorola_scout-modules",
    "vendor/mediatek/kernel_modules": "android_vendor_mediatek_kernel_modules",
    "motorola/kernel/modules": "android_motorola_kernel_modules",
    "build/bazel_mgk_rules": "android-build-bazel_mgk_rules"
}

workspace_dir = os.path.expanduser("~/scout_kernel")
patches_dir = os.path.expanduser("~/scout_patches")
os.makedirs(patches_dir, exist_ok=True)

print("====================================================")
print("PREPARING GIT COMMIT BRANCHES AND FORMATTING PATCHES")
print("====================================================")

for rel_path, repo_name in repos.items():
    repo_path = os.path.join(workspace_dir, rel_path)
    if not os.path.exists(repo_path):
        print(f"Skipping {rel_path} (does not exist)")
        continue

    print(f"\nProcessing repository: {rel_path}")
    
    # 1. Checkout default branch base to ensure clean history reset
    # Run git status to see if it has a tracking branch
    print("  Resetting branch lineage-23.0-fixes to clean base lineage-23.0...")
    subprocess.run(["git", "checkout", "-B", "lineage-23.0-fixes", "lineage-23.0"], cwd=repo_path, stderr=subprocess.DEVNULL)
    
    # 2. Stage changes
    print("  Staging changes...")
    subprocess.run(["git", "add", "-A"], cwd=repo_path)
    
    # 3. Commit changes
    print("  Committing changes...")
    commit_msg = f"scout: Fix compilation and configuration for LineageOS 23.0\n\n- Fix MIN/MAX macro redefinition errors\n- Ensure correct package dependencies and module layouts\n- Enable required modules for clean boot"
    subprocess.run(["git", "commit", "-m", commit_msg], cwd=repo_path)
    
    # 4. Generate format-patch
    patch_file = os.path.join(patches_dir, f"{repo_name}.patch")
    print(f"  Generating format-patch to: {patch_file}")
    with open(patch_file, "w") as f:
        subprocess.run(["git", "format-patch", "-1", "HEAD", "--stdout"], cwd=repo_path, stdout=f)

print("\n====================================================")
print("ALL PATCHES GENERATED SUCCESSFULLY IN ~/scout_patches/")
print("====================================================")
subprocess.run(["ls", "-la", patches_dir])
