export default {
  resource: "admin.adminPlugins",
  path: "/plugins",

  map() {
    this.route("npn-weekly-challenge");
  },
};
