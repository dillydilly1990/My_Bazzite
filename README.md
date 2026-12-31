# My_Bazzite &nbsp; [![bluebuild build badge](https://github.com/dillydilly1990/my_bazzite/actions/workflows/build.yml/badge.svg)](https://github.com/dillydilly1990/my_bazzite/actions/workflows/build.yml)

See the [BlueBuild docs](https://blue-build.org/how-to/setup/) for quick setup instructions for setting up your own repository based on this template.

## Images

This repo builds two images from the recipes in `recipes/`. Pick one to install:

| Image | Base | Recipe | Use for |
|-------|------|--------|---------|
| `bazzite-deck` | `bazzite-deck` | `recipes/bazzite-deck.yml` | Steam Deck gaming image |
| `bazzite_htpc` | `bazzite-dx` | `recipes/bazzite-dx-htpc.yml` | Home theater PC |

## Installation

> [!WARNING]  
> [This is an experimental feature](https://www.fedoraproject.org/wiki/Changes/OstreeNativeContainerStable), try at your own discretion.

Choose one of the options below. Both install the same way: rebase to the unsigned image first, reboot, then rebase to the signed image, and reboot again.

### Option 1: `bazzite-deck` (Steam Deck gaming)

- First rebase to the unsigned image, to get the proper signing keys and policies installed:
  ```
  rpm-ostree rebase ostree-unverified-registry:ghcr.io/dillydilly1990/bazzite-deck:latest
  ```
- Reboot to complete the rebase:
  ```
  systemctl reboot
  ```
- Then rebase to the signed image, like so:
  ```
  rpm-ostree rebase ostree-image-signed:docker://ghcr.io/dillydilly1990/bazzite-deck:latest
  ```
- Reboot again to complete the installation
  ```
  systemctl reboot
  ```

### Option 2: `bazzite_htpc` (home theater PC)

- First rebase to the unsigned image, to get the proper signing keys and policies installed:
  ```
  rpm-ostree rebase ostree-unverified-registry:ghcr.io/dillydilly1990/bazzite_htpc:latest
  ```
- Reboot to complete the rebase:
  ```
  systemctl reboot
  ```
- Then rebase to the signed image, like so:
  ```
  rpm-ostree rebase ostree-image-signed:docker://ghcr.io/dillydilly1990/bazzite_htpc:latest
  ```
- Reboot again to complete the installation
  ```
  systemctl reboot
  ```

The `latest` tag will automatically point to the latest build. That build will still always use the Fedora version specified in the recipe, so you won't get accidentally updated to the next major version.

## ISO

If build on Fedora Atomic, you can generate an offline ISO with the instructions available [here](https://blue-build.org/how-to/generate-iso/#_top). These ISOs cannot unfortunately be distributed on GitHub for free due to large sizes, so for public projects something else has to be used for hosting.

## Verification

These images are signed with [Sigstore](https://www.sigstore.dev/)'s [cosign](https://github.com/sigstore/cosign). You can verify the signature by downloading the `cosign.pub` file from this repo and running the command for the image you installed:

```bash
cosign verify --key cosign.pub ghcr.io/dillydilly1990/bazzite-deck
cosign verify --key cosign.pub ghcr.io/dillydilly1990/bazzite_htpc
```
