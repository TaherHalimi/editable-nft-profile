const { expect } = require("chai");
const { ethers } = require("hardhat");

const b64 = (uri) => Buffer.from(uri.split(",")[1], "base64").toString();
const meta = async (n, id) => JSON.parse(b64(await n.tokenURI(id)));

async function setup() {
  const [alice, bob] = await ethers.getSigners();
  const n = await ethers.deployContract("ProfileNFT");
  await n.mint("Alice", "hello", "0xff00a5");
  return { n, alice, bob };
}

describe("ProfileNFT", () => {
  it("builds valid on-chain JSON and SVG", async () => {
    const { n } = await setup();
    const m = await meta(n, 1);
    expect(m.name).to.equal("Alice");
    expect(m.description).to.equal("hello");
    expect(b64(m.image)).to.contain("#ff00a5").and.contain(">#1<");
  });

  it("holder edits and ERC-4906 tells marketplaces to refresh", async () => {
    const { n } = await setup();
    await expect(n.edit(1, "Al", "new", "0x000000")).to.emit(n, "MetadataUpdate").withArgs(1);
    expect((await meta(n, 1)).name).to.equal("Al");
    expect(await n.supportsInterface("0x49064906")).to.equal(true);
    expect(await n.supportsInterface("0x80ac58cd")).to.equal(true);
  });

  it("text cannot break out of the JSON", async () => {
    const { n } = await setup();
    const name = '","image":"evil';
    const bio = 'a\\b\n"c"\t<script>\u0001';
    await n.edit(1, name, bio, "0x000000");
    const m = await meta(n, 1);
    expect(m.name).to.equal(name);
    expect(m.description).to.equal(bio);
    expect(m.image).to.match(/^data:image\/svg/);
  });

  it("strangers and approved operators cannot edit or freeze", async () => {
    const { n, bob } = await setup();
    await n.setApprovalForAll(bob.address, true);
    await expect(n.connect(bob).edit(1, "x", "x", "0x000000")).to.be.revertedWithCustomError(n, "NotHolder");
    await expect(n.connect(bob).freeze(1)).to.be.revertedWithCustomError(n, "NotHolder");
  });

  it("edit rights follow the token", async () => {
    const { n, alice, bob } = await setup();
    await n.transferFrom(alice.address, bob.address, 1);
    await expect(n.edit(1, "x", "x", "0x000000")).to.be.revertedWithCustomError(n, "NotHolder");
    await n.connect(bob).edit(1, "Bob", "", "0x000000");
    expect((await meta(n, 1)).name).to.equal("Bob");
  });

  it("freeze is permanent, even after a transfer", async () => {
    const { n, alice, bob } = await setup();
    await n.freeze(1);
    await n.transferFrom(alice.address, bob.address, 1);
    await expect(n.connect(bob).edit(1, "x", "x", "0x000000")).to.be.revertedWithCustomError(n, "Frozen");
    expect((await meta(n, 1)).attributes[0].value).to.equal("yes");
  });

  it("enforces length limits at the boundary, and unknown ids revert", async () => {
    const { n } = await setup();
    await n.edit(1, "a".repeat(32), "b".repeat(160), "0x000000");
    await expect(n.edit(1, "a".repeat(33), "", "0x000000")).to.be.revertedWithCustomError(n, "TooLong");
    await expect(n.mint("", "b".repeat(161), "0x000000")).to.be.revertedWithCustomError(n, "TooLong");
    await expect(n.tokenURI(99)).to.be.revertedWithCustomError(n, "ERC721NonexistentToken");
  });
});
